#!/usr/bin/env bash
set -euo pipefail

: "${REPO_FULL_NAME:?REPO_FULL_NAME is required}"
: "${ISSUE_NUMBER:?ISSUE_NUMBER is required}"
: "${BASE_SHA:?BASE_SHA is required}"

BASE_BRANCH="${BASE_BRANCH:-main}"
SPEC_FILE="${SPEC_FILE:-/workspace/out/spec.md}"
GITHUB_API_URL="${GITHUB_API_URL:-https://api.github.com}"
script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GH_APP_TOKEN_SCRIPT="${GH_APP_TOKEN_SCRIPT:-${script_dir}/gh-app-token.sh}"

fail() {
  echo "$*" >&2
  exit 1
}

[[ -f "$SPEC_FILE" ]] || fail "spec file not found: ${SPEC_FILE}"
size="$(wc -c < "$SPEC_FILE" | tr -d ' ')"
(( size > 0 )) || fail "spec file is empty: ${SPEC_FILE}"
(( size <= 262144 )) || fail "spec file is too large: ${size} bytes (max 262144)"
first_line="$(awk 'NF { print; exit }' "$SPEC_FILE")"
[[ "$first_line" == "# "* ]] || fail "spec must start with a Markdown heading (# )"

file_path="docs/specs/issue-${ISSUE_NUMBER}.md"
branch="ai/spec-${ISSUE_NUMBER}"
pr_title="docs: spec for issue #${ISSUE_NUMBER}"

GITHUB_TOKEN="$(bash "$GH_APP_TOKEN_SCRIPT")"
export GITHUB_TOKEN

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
req="$tmp/request.json"
resp="$tmp/response.json"

gh_curl() {
  curl -fsS \
    -H "Authorization: Bearer ${GITHUB_TOKEN}" \
    -H "Accept: application/vnd.github+json" \
    "$@"
}

post_json() {
  local path="$1"
  gh_curl -X POST \
    -H "Content-Type: application/json" \
    --data-binary "@${req}" \
    "${GITHUB_API_URL}${path}"
}

pulls_json="$(gh_curl "${GITHUB_API_URL}/repos/${REPO_FULL_NAME}/pulls?state=all&per_page=100")"
if jq -e --arg branch "$branch" 'any(.[]; .head.ref == $branch)' <<<"$pulls_json" >/dev/null; then
  echo "PR already exists for ${branch}; skipping"
  exit 0
fi

code="$(curl -sS -o "$resp" -w '%{http_code}' \
  -H "Authorization: Bearer ${GITHUB_TOKEN}" \
  -H "Accept: application/vnd.github+json" \
  "${GITHUB_API_URL}/repos/${REPO_FULL_NAME}/git/ref/heads/${branch}")"
case "$code" in
  404) ;;
  200) fail "branch ${branch} already exists without a PR; clean it up manually" ;;
  *) fail "failed to check branch ${branch}: HTTP ${code}" ;;
esac

base_commit="$(gh_curl "${GITHUB_API_URL}/repos/${REPO_FULL_NAME}/git/commits/${BASE_SHA}")"
base_tree="$(jq -er .tree.sha <<<"$base_commit")" || fail "cannot read base tree from commit ${BASE_SHA}"
base_tree_json="$(gh_curl "${GITHUB_API_URL}/repos/${REPO_FULL_NAME}/git/trees/${base_tree}?recursive=1")"
if jq -e --arg path "$file_path" 'any(.tree[]?; .path == $path)' <<<"$base_tree_json" >/dev/null; then
  fail "base tree already contains ${file_path}; refusing to modify an existing file"
fi

content_b64="$(openssl base64 -A -in "$SPEC_FILE")"
jq -n --arg content "$content_b64" '{content: $content, encoding: "base64"}' > "$req"
blob_sha="$(post_json "/repos/${REPO_FULL_NAME}/git/blobs" | jq -er .sha)" || fail "failed to create blob"

jq -n \
  --arg base_tree "$base_tree" \
  --arg path "$file_path" \
  --arg sha "$blob_sha" '
  {
    base_tree: $base_tree,
    tree: [{path: $path, mode: "100644", type: "blob", sha: $sha}]
  }' > "$req"
new_tree_sha="$(post_json "/repos/${REPO_FULL_NAME}/git/trees" | jq -er .sha)" || fail "failed to create tree"
new_tree_json="$(gh_curl "${GITHUB_API_URL}/repos/${REPO_FULL_NAME}/git/trees/${new_tree_sha}?recursive=1")"

if ! jq -en \
  --argjson base "$base_tree_json" \
  --argjson new "$new_tree_json" \
  --arg path "$file_path" \
  --arg sha "$blob_sha" '
  def norm: (.tree // []) | map(select(.type == "blob") | {path: .path, mode: .mode, type: .type, sha: .sha}) | sort_by(.path);
  ($base | norm) as $b |
  ($new | norm) as $n |
  ($n | length) == ($b | length) + 1 and
  ([$n[] | select(.path != $path)] == $b) and
  ([$n[] | select(.path == $path)] == [{path: $path, mode: "100644", type: "blob", sha: $sha}])
  ' >/dev/null; then
  fail "tree diff validation failed: expected exactly one added file at ${file_path}"
fi

jq -n \
  --arg message "docs: add spec for issue #${ISSUE_NUMBER}" \
  --arg tree "$new_tree_sha" \
  --arg parent "$BASE_SHA" '
  {message: $message, tree: $tree, parents: [$parent]}' > "$req"
commit_sha="$(post_json "/repos/${REPO_FULL_NAME}/git/commits" | jq -er .sha)" || fail "failed to create commit"

jq -n --arg ref "refs/heads/${branch}" --arg sha "$commit_sha" \
  '{ref: $ref, sha: $sha}' > "$req"
post_json "/repos/${REPO_FULL_NAME}/git/refs" >/dev/null || fail "failed to create branch ${branch}"

open_questions="$(awk '
  /^## Open questions[[:space:]]*$/ { collecting = 1; next }
  collecting && /^## / { exit }
  collecting { lines[++n] = $0 }
  END {
    first = 1
    while (first <= n && lines[first] ~ /^[[:space:]]*$/) first++
    last = n
    while (last >= first && lines[last] ~ /^[[:space:]]*$/) last--
    for (i = first; i <= last; i++) print lines[i]
  }' "$SPEC_FILE")"
[[ -n "$open_questions" ]] || open_questions="None"

pr_body="$(printf 'Specification draft for #%s.\n\n## Open questions\n\n%s' "$ISSUE_NUMBER" "$open_questions")"
jq -n \
  --arg title "$pr_title" \
  --arg head "$branch" \
  --arg base "$BASE_BRANCH" \
  --arg body "$pr_body" '
  {title: $title, head: $head, base: $base, body: $body, draft: true}' > "$req"
pr_json="$(post_json "/repos/${REPO_FULL_NAME}/pulls")" || fail "failed to create Draft PR"
jq -er .html_url <<<"$pr_json"
