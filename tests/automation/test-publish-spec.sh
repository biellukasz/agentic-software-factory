#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
source "$script_dir/lib.sh"

repo_root="$(cd "$script_dir/../.." && pwd)"
publish_script="$repo_root/infrastructure/automation/scripts/publish-spec.sh"

new_tmpdir
printf '#!/usr/bin/env bash\necho fake-token\n' > "$TMPDIR_TEST/fake-token.sh"

write_stub curl <<'EOF'
#!/usr/bin/env bash
method=GET
out=""
data=""
want_code=0
url=""
while (( $# )); do
  case "$1" in
    -X) method="$2"; shift 2 ;;
    -o) out="$2"; shift 2 ;;
    --data-binary) data="$2"; shift 2 ;;
    -w) want_code=1; shift 2 ;;
    -H|--cacert) shift 2 ;;
    -f|-s|-S|-fsS) shift ;;
    *) url="$1"; shift ;;
  esac
done
printf '%s %s\n' "$method" "$url" >> "$TMPDIR_TEST/calls.log"

gh="https://gh.test/repos/biellukasz/factory-payment-demo"
code=200
body='{}'
req_dir="$TMPDIR_TEST/requests"
mkdir -p "$req_dir"
save_req() {
  if [[ "$data" == @* ]]; then
    cp "${data#@}" "$req_dir/$1"
  fi
}

case "$method $url" in
  "GET $gh/pulls?state=all&per_page=100")
    body="$(cat "$TMPDIR_TEST/pulls.json" 2>/dev/null || echo '[]')"
    ;;
  "GET $gh/git/ref/heads/ai/spec-7")
    code="$(cat "$TMPDIR_TEST/branch.code" 2>/dev/null || echo 404)"
    body='{}'
    ;;
  "GET $gh/git/commits/basesha")
    body="$(cat "$TMPDIR_TEST/base-commit.json" 2>/dev/null || echo '{"tree":{"sha":"basetree"}}')"
    ;;
  "GET $gh/git/trees/basetree?recursive=1")
    body="$(cat "$TMPDIR_TEST/base-tree.json" 2>/dev/null || echo '{"tree":[{"path":"README.md","mode":"100644","type":"blob","sha":"readmesha"}]}')"
    ;;
  "POST $gh/git/blobs")
    save_req blobs.json
    body="$(cat "$TMPDIR_TEST/blob-response.json" 2>/dev/null || echo '{"sha":"blobsha"}')"
    ;;
  "POST $gh/git/trees")
    save_req trees.json
    body="$(cat "$TMPDIR_TEST/tree-response.json" 2>/dev/null || echo '{"sha":"newtree"}')"
    ;;
  "GET $gh/git/trees/newtree?recursive=1")
    body="$(cat "$TMPDIR_TEST/new-tree.json" 2>/dev/null || echo '{"tree":[{"path":"README.md","mode":"100644","type":"blob","sha":"readmesha"},{"path":"docs","mode":"040000","type":"tree","sha":"docstree"},{"path":"docs/specs","mode":"040000","type":"tree","sha":"specstree"},{"path":"docs/specs/issue-7.md","mode":"100644","type":"blob","sha":"blobsha"}]}')"
    ;;
  "POST $gh/git/commits")
    save_req commits.json
    body='{"sha":"commitsha"}'
    ;;
  "POST $gh/git/refs")
    save_req refs.json
    body='{}'
    ;;
  "POST $gh/pulls")
    save_req pulls-post.json
    body='{"html_url":"https://github.com/biellukasz/factory-payment-demo/pull/9"}'
    ;;
  *)
    echo "unexpected curl: $method $url" >&2
    exit 1
    ;;
esac

[[ -n "$out" ]] && printf '%s' "$body" > "$out"
if (( want_code )); then
  printf '%s' "$code"
else
  printf '%s' "$body"
fi
EOF

spec="$TMPDIR_TEST/spec.md"
run_publish() {
  env GH_APP_TOKEN_SCRIPT="$TMPDIR_TEST/fake-token.sh" \
    GITHUB_API_URL=https://gh.test \
    REPO_FULL_NAME=biellukasz/factory-payment-demo \
    ISSUE_NUMBER=7 BASE_SHA=basesha BASE_BRANCH=main SPEC_FILE="$spec" \
    bash "$publish_script"
}
reset_case() {
  : > "$TMPDIR_TEST/calls.log"
  rm -rf "$TMPDIR_TEST/requests" "$TMPDIR_TEST/pulls.json" "$TMPDIR_TEST/branch.code" \
    "$TMPDIR_TEST/base-commit.json" "$TMPDIR_TEST/base-tree.json" \
    "$TMPDIR_TEST/blob-response.json" "$TMPDIR_TEST/tree-response.json" \
    "$TMPDIR_TEST/new-tree.json" "$spec"
}

# 1. happy path: exact API sequence, payloads, Open questions extraction
reset_case
printf '%s\n' '# PLN limit spec' '' '## Scope' '' 'Limit 100000 grosze.' '' \
  '## Open questions' '' '- Should 100000 be included?' '- Which currency?' '' '## Out of scope' '' 'EUR' > "$spec"
out="$(run_publish)"
assert_eq "https://github.com/biellukasz/factory-payment-demo/pull/9" "$out" "PR URL output"
expected_calls="GET https://gh.test/repos/biellukasz/factory-payment-demo/pulls?state=all&per_page=100
GET https://gh.test/repos/biellukasz/factory-payment-demo/git/ref/heads/ai/spec-7
GET https://gh.test/repos/biellukasz/factory-payment-demo/git/commits/basesha
GET https://gh.test/repos/biellukasz/factory-payment-demo/git/trees/basetree?recursive=1
POST https://gh.test/repos/biellukasz/factory-payment-demo/git/blobs
POST https://gh.test/repos/biellukasz/factory-payment-demo/git/trees
GET https://gh.test/repos/biellukasz/factory-payment-demo/git/trees/newtree?recursive=1
POST https://gh.test/repos/biellukasz/factory-payment-demo/git/commits
POST https://gh.test/repos/biellukasz/factory-payment-demo/git/refs
POST https://gh.test/repos/biellukasz/factory-payment-demo/pulls"
assert_eq "$expected_calls" "$(cat "$TMPDIR_TEST/calls.log")" "exact GitHub API call sequence"

assert_eq "base64" "$(jq -r .encoding "$TMPDIR_TEST/requests/blobs.json")" "blob encoding"
decoded="$(jq -r .content "$TMPDIR_TEST/requests/blobs.json" | openssl base64 -d -A)"
assert_eq "$(cat "$spec")" "$decoded" "blob content equals spec file"
tree_req="$(cat "$TMPDIR_TEST/requests/trees.json")"
assert_eq "basetree" "$(jq -r .base_tree <<<"$tree_req")" "tree base_tree"
assert_eq 1 "$(jq '.tree | length' <<<"$tree_req")" "single tree entry"
assert_eq '{"path":"docs/specs/issue-7.md","mode":"100644","type":"blob","sha":"blobsha"}' \
  "$(jq -c '.tree[0]' <<<"$tree_req")" "tree entry"
commit_req="$(cat "$TMPDIR_TEST/requests/commits.json")"
assert_contains "$(jq -r .message <<<"$commit_req")" "issue #7" "commit message mentions issue"
assert_eq '["basesha"]' "$(jq -c .parents <<<"$commit_req")" "commit parent base sha"
assert_eq "newtree" "$(jq -r .tree <<<"$commit_req")" "commit tree"
assert_eq '{"ref":"refs/heads/ai/spec-7","sha":"commitsha"}' "$(jq -c . "$TMPDIR_TEST/requests/refs.json")" "ref payload"
pr_req="$(cat "$TMPDIR_TEST/requests/pulls-post.json")"
assert_eq "true" "$(jq -r .draft <<<"$pr_req")" "PR is draft"
assert_eq "ai/spec-7" "$(jq -r .head <<<"$pr_req")" "PR head"
assert_eq "main" "$(jq -r .base <<<"$pr_req")" "PR base"
assert_eq "docs: spec for issue #7" "$(jq -r .title <<<"$pr_req")" "PR title"
assert_eq "Specification draft for #7.

## Open questions

- Should 100000 be included?
- Which currency?" "$(jq -r .body <<<"$pr_req")" "PR body Open questions"

# 2. missing Open questions section -> None
reset_case
printf '%s\n' '  ' '# Plain spec' '' '## Scope' 'Only scope.' > "$spec"
run_publish > /dev/null
assert_eq "Specification draft for #7.

## Open questions

None" "$(jq -r .body "$TMPDIR_TEST/requests/pulls-post.json")" "fallback None"

# 3. rejects empty, non-heading and oversized specs before any GitHub call
for case_name in empty heading oversized; do
  reset_case
  case "$case_name" in
    empty) : > "$spec" ;;
    heading) printf '%s\n' 'not a heading' > "$spec" ;;
    oversized)
      printf '# H\n' > "$spec"
      head -c 262145 /dev/zero | tr '\0' 'a' >> "$spec"
      ;;
  esac
  if run_publish >"$TMPDIR_TEST/out.log" 2>"$TMPDIR_TEST/err.log"; then
    fail "publish should reject $case_name spec"
  fi
  [[ ! -s "$TMPDIR_TEST/calls.log" ]] || fail "$case_name spec made GitHub calls"
  if [[ "$case_name" == oversized ]]; then
    assert_contains "$(cat "$TMPDIR_TEST/err.log")" "too large" "oversized rejection reason"
  fi
done

# 4. rejects when base tree already contains target file path
reset_case
printf '%s\n' '# Spec' > "$spec"
printf '%s' '{"tree":[{"path":"README.md","mode":"100644","type":"blob","sha":"readmesha"},{"path":"docs/specs/issue-7.md","mode":"100644","type":"blob","sha":"oldsha"}]}' > "$TMPDIR_TEST/base-tree.json"
if run_publish >"$TMPDIR_TEST/out.log" 2>"$TMPDIR_TEST/err.log"; then
  fail "publish must reject existing target file in base tree"
fi
if grep -q "^POST " "$TMPDIR_TEST/calls.log"; then
  fail "no POST calls allowed when target file exists in base tree"
fi

# 5. existing PR is skipped (exit 0, only PR list call)
reset_case
printf '%s\n' '# Spec' > "$spec"
printf '%s' '[{"head":{"ref":"ai/spec-7"},"state":"merged"}]' > "$TMPDIR_TEST/pulls.json"
run_publish > "$TMPDIR_TEST/out.log"
assert_contains "$(cat "$TMPDIR_TEST/out.log")" "ai/spec-7" "skip log mentions branch"
assert_eq "GET https://gh.test/repos/biellukasz/factory-payment-demo/pulls?state=all&per_page=100" "$(cat "$TMPDIR_TEST/calls.log")" "only PR list call on existing PR"

# 6. existing branch without PR fails
reset_case
printf '%s\n' '# Spec' > "$spec"
printf '200' > "$TMPDIR_TEST/branch.code"
if run_publish >"$TMPDIR_TEST/out.log" 2>"$TMPDIR_TEST/err.log"; then
  fail "existing branch without PR must fail"
fi
if grep -q "^POST " "$TMPDIR_TEST/calls.log"; then
  fail "no POST calls allowed when branch exists"
fi

# 7. new tree validation: mismatch fails before commit/ref/PR creation
reset_case
printf '%s\n' '# Spec' > "$spec"
printf '%s' '{"tree":[{"path":"README.md","mode":"100644","type":"blob","sha":"changedsha"},{"path":"docs/specs/issue-7.md","mode":"100644","type":"blob","sha":"blobsha"}]}' > "$TMPDIR_TEST/new-tree.json"
if run_publish >"$TMPDIR_TEST/out.log" 2>"$TMPDIR_TEST/err.log"; then
  fail "tree validation mismatch must fail"
fi
assert_contains "$(cat "$TMPDIR_TEST/err.log")" "tree" "tree validation error mentions tree"
if grep -Eq "^POST https://gh.test/.*/(git/commits|git/refs|pulls)$" "$TMPDIR_TEST/calls.log"; then
  fail "mismatched tree must not create commit/ref/PR"
fi

echo "[PASS] publish-spec"
