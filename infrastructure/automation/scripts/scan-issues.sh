#!/usr/bin/env bash
set -euo pipefail

: "${REPO_FULL_NAME:?REPO_FULL_NAME is required}"
: "${SA_TOKEN_PATH:?SA_TOKEN_PATH is required}"
: "${SA_CA_PATH:?SA_CA_PATH is required}"

LABEL="${LABEL:-ai-spec}"
BASE_BRANCH="${BASE_BRANCH:-main}"
NAMESPACE="${NAMESPACE:-factory-automation}"
KUBE_API="${KUBE_API:-https://kubernetes.default.svc}"
GITHUB_API_URL="${GITHUB_API_URL:-https://api.github.com}"
MAX_RESTARTS="${MAX_RESTARTS:-3}"

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GH_APP_TOKEN_SCRIPT="${GH_APP_TOKEN_SCRIPT:-${script_dir}/gh-app-token.sh}"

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

kube_curl() {
  local method="$1" url="$2" data="${3:-}"
  if [[ -n "$data" ]]; then
    curl -sS --cacert "$SA_CA_PATH" \
      -H "Authorization: Bearer $(cat "$SA_TOKEN_PATH")" \
      -H "Content-Type: application/json" \
      -o "$resp" -w '%{http_code}' -X "$method" \
      --data-binary "@${data}" "$url"
  else
    curl -sS --cacert "$SA_CA_PATH" \
      -H "Authorization: Bearer $(cat "$SA_TOKEN_PATH")" \
      -o "$resp" -w '%{http_code}' -X "$method" "$url"
  fi
}

base_sha="$(gh_curl "${GITHUB_API_URL}/repos/${REPO_FULL_NAME}/commits/${BASE_BRANCH}" | jq -er .sha)"
pulls_json="$(gh_curl "${GITHUB_API_URL}/repos/${REPO_FULL_NAME}/pulls?state=all&per_page=100")"
issues_json="$(gh_curl "${GITHUB_API_URL}/repos/${REPO_FULL_NAME}/issues?state=open&labels=${LABEL}&per_page=100")"

pipelineruns_url="${KUBE_API}/apis/tekton.dev/v1/namespaces/${NAMESPACE}/pipelineruns"

build_run() {
  local run_name="$1" issue_number="$2" issue_title="$3" issue_body="$4" retries="$5"
  jq -n \
    --arg name "$run_name" \
    --arg namespace "$NAMESPACE" \
    --arg repo "$REPO_FULL_NAME" \
    --arg base_branch "$BASE_BRANCH" \
    --arg base_sha "$base_sha" \
    --arg issue_number "$issue_number" \
    --arg issue_title "$issue_title" \
    --arg issue_body "$issue_body" \
    --arg retries "$retries" '
    {
      apiVersion: "tekton.dev/v1",
      kind: "PipelineRun",
      metadata: {
        name: $name,
        namespace: $namespace,
        annotations: {"factory-automation/retries": $retries}
      },
      spec: {
        pipelineRef: {name: "ai-spec"},
        params: [
          {name: "repo-full-name", value: $repo},
          {name: "base-branch", value: $base_branch},
          {name: "base-sha", value: $base_sha},
          {name: "issue-number", value: $issue_number},
          {name: "issue-title", value: $issue_title},
          {name: "issue-body", value: $issue_body}
        ],
        taskRunTemplate: {serviceAccountName: "ai-spec-runner"},
        timeouts: {pipeline: "45m0s", tasks: "40m0s", finally: "5m0s"},
        workspaces: [
          {
            name: "work",
            volumeClaimTemplate: {
              spec: {
                accessModes: ["ReadWriteOnce"],
                resources: {requests: {storage: "1Gi"}}
              }
            }
          }
        ]
      }
    }' > "$req"
}

process_issue() {
  local issue_json="$1"
  local n title body branch run_name code status retries next_retries attempt

  n="$(jq -r .number <<<"$issue_json")"
  title="$(jq -r .title <<<"$issue_json")"
  body="$(jq -r '.body // ""' <<<"$issue_json")"
  branch="ai/spec-${n}"
  run_name="ai-spec-${n}"

  if jq -e --arg branch "$branch" 'any(.[]; .head.ref == $branch)' <<<"$pulls_json" >/dev/null; then
    echo "#${n}: skipped (PR exists for ${branch})"
    return 0
  fi

  code="$(curl -sS -o "$resp" -w '%{http_code}' \
    -H "Authorization: Bearer ${GITHUB_TOKEN}" \
    -H "Accept: application/vnd.github+json" \
    "${GITHUB_API_URL}/repos/${REPO_FULL_NAME}/git/ref/heads/${branch}")"
  case "$code" in
    404) ;;
    200)
      echo "#${n}: skipped (branch ${branch} already exists without a PR; clean it up manually)"
      return 0
      ;;
    *)
      echo "#${n}: failed to check branch ${branch}: HTTP ${code}" >&2
      return 1
      ;;
  esac

  attempt=0
  while true; do
    attempt=$((attempt + 1))
    if (( attempt > 5 )); then
      echo "#${n}: giving up after repeated PipelineRun conflicts" >&2
      return 1
    fi

    code="$(kube_curl GET "${pipelineruns_url}/${run_name}")"
    if [[ "$code" == "200" ]]; then
      status="$(jq -r '.status.conditions[]? | select(.type == "Succeeded") | .status' "$resp" | head -n1)"
      if [[ "$status" == "True" || "$status" == "Unknown" ]]; then
        echo "#${n}: skipped (PipelineRun ${run_name} already exists with status ${status})"
        return 0
      fi
      retries="$(jq -r '.metadata.annotations["factory-automation/retries"] // "0"' "$resp")"
      if (( retries >= MAX_RESTARTS )); then
        echo "#${n}: skipped (PipelineRun ${run_name} failed after ${retries} retries)"
        return 0
      fi
      next_retries=$((retries + 1))
      echo "#${n}: failed PipelineRun ${run_name} deleted and recreated (retry ${next_retries}/${MAX_RESTARTS})"
      delete_code="$(kube_curl DELETE "${pipelineruns_url}/${run_name}")"
      case "$delete_code" in
        200|202|404) ;;
        *) echo "#${n}: failed to delete ${run_name}: HTTP ${delete_code}" >&2; return 1 ;;
      esac
      build_run "$run_name" "$n" "$title" "$body" "$next_retries"
      code="$(kube_curl POST "$pipelineruns_url" "$req")"
      case "$code" in
        200|201|202) echo "#${n}: started ${run_name}"; return 0 ;;
        409) continue ;;
        *) echo "#${n}: failed to create ${run_name}: HTTP ${code}: $(cat "$resp")" >&2; return 1 ;;
      esac
    elif [[ "$code" == "404" ]]; then
      build_run "$run_name" "$n" "$title" "$body" "0"
      code="$(kube_curl POST "$pipelineruns_url" "$req")"
      case "$code" in
        200|201|202) echo "#${n}: started ${run_name}"; return 0 ;;
        409) continue ;;
        *) echo "#${n}: failed to create ${run_name}: HTTP ${code}: $(cat "$resp")" >&2; return 1 ;;
      esac
    else
      echo "#${n}: failed to read PipelineRun ${run_name}: HTTP ${code}" >&2
      return 1
    fi
  done
}

failed=0
while IFS= read -r number; do
  issue_json="$(jq -c --argjson n "$number" '.[] | select(.number == $n)' <<<"$issues_json")"
  process_issue "$issue_json" || failed=1
done < <(jq -r '.[] | select(.pull_request == null) | .number' <<<"$issues_json")

exit "$failed"
