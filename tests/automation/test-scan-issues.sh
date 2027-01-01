#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
source "$script_dir/lib.sh"

repo_root="$(cd "$script_dir/../.." && pwd)"
scan_script="$repo_root/infrastructure/automation/scripts/scan-issues.sh"

new_tmpdir
printf 'test-token\n' > "$TMPDIR_TEST/token"
printf 'test-ca\n' > "$TMPDIR_TEST/ca.crt"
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

gh_base="http://gh.test/repos/biellukasz/factory-payment-demo"
kube_base="http://kube.test/apis/tekton.dev/v1/namespaces/factory-automation/pipelineruns"
code=200
body='{}'

case "$method $url" in
  "GET $gh_base/commits/main")
    body='{"sha":"deadbeef"}'
    ;;
  "GET $gh_base/pulls?state=all&per_page=100")
    body="$(cat "$TMPDIR_TEST/pulls.json" 2>/dev/null || echo '[]')"
    ;;
  "GET $gh_base/issues?state=open&labels=ai-spec&per_page=100")
    body="$(cat "$TMPDIR_TEST/issues.json" 2>/dev/null || echo '[]')"
    ;;
  "GET $gh_base/git/ref/heads/ai/spec-"*)
    n="${url##*ai/spec-}"
    code="$(cat "$TMPDIR_TEST/branch-${n}.code" 2>/dev/null || echo 404)"
    body='{}'
    ;;
  "POST $kube_base")
    count=0
    [[ -f "$TMPDIR_TEST/post-count" ]] && count="$(cat "$TMPDIR_TEST/post-count")"
    count=$((count + 1))
    printf '%s' "$count" > "$TMPDIR_TEST/post-count"
    mkdir -p "$TMPDIR_TEST/posts"
    cp "${data#@}" "$TMPDIR_TEST/posts/${count}.json"
    if [[ -f "$TMPDIR_TEST/post.code.${count}" ]]; then
      code="$(cat "$TMPDIR_TEST/post.code.${count}")"
    else
      code="$(cat "$TMPDIR_TEST/post.code" 2>/dev/null || echo 201)"
    fi
    body='{}'
    ;;
  "DELETE $kube_base/"*)
    printf '%s\n' "$url" >> "$TMPDIR_TEST/deletes.log"
    code=200
    body='{}'
    ;;
  "GET $kube_base/"*)
    name="${url##*/}"
    n="${name##ai-spec-}"
    if [[ -f "$TMPDIR_TEST/run-${n}-hidden-until-post" ]] && [[ ! -f "$TMPDIR_TEST/post-count" ]]; then
      code=404
      body='{"message":"not found"}'
    elif [[ -f "$TMPDIR_TEST/run-${n}.json" ]]; then
      code="$(cat "$TMPDIR_TEST/run-${n}.code" 2>/dev/null || echo 200)"
      body="$(cat "$TMPDIR_TEST/run-${n}.json")"
    else
      code="$(cat "$TMPDIR_TEST/run-${n}.code" 2>/dev/null || echo 404)"
      body='{"message":"not found"}'
    fi
    ;;
esac

if [[ -n "$out" ]]; then
  printf '%s' "$body" > "$out"
fi
if (( want_code )); then
  printf '%s' "$code"
else
  printf '%s' "$body"
fi
EOF

run_scan() {
  env GITHUB_APP_ID=1 GITHUB_APP_INSTALLATION_ID=2 GITHUB_APP_PRIVATE_KEY=x \
    GH_APP_TOKEN_SCRIPT="$TMPDIR_TEST/fake-token.sh" \
    REPO_FULL_NAME=biellukasz/factory-payment-demo \
    GITHUB_API_URL=http://gh.test \
    KUBE_API=http://kube.test \
    SA_TOKEN_PATH="$TMPDIR_TEST/token" SA_CA_PATH="$TMPDIR_TEST/ca.crt" \
    bash "$scan_script"
}

reset_case() {
  : > "$TMPDIR_TEST/calls.log"
  rm -rf "$TMPDIR_TEST/posts" "$TMPDIR_TEST/deletes.log" "$TMPDIR_TEST/post-count" \
    "$TMPDIR_TEST/post.code" "$TMPDIR_TEST/post.code."* \
    "$TMPDIR_TEST/run-"*.json "$TMPDIR_TEST/run-"*.code "$TMPDIR_TEST/run-"*-hidden-until-post \
    "$TMPDIR_TEST/branch-"*.code "$TMPDIR_TEST/pulls.json" "$TMPDIR_TEST/issues.json" "$TMPDIR_TEST/PWNED"
}

# 1. creates PipelineRun for eligible Issue; ignores PR entries and never evaluates shell metacharacters
reset_case
printf '%s' '[]' > "$TMPDIR_TEST/pulls.json"
jq -n '[
  {number: 7, title: "Fix \"PLN\" limit\n$(touch PWNED)", body: "Body with `backticks` and $(touch PWNED)"},
  {number: 8, title: "A PR entry", body: "ignored", pull_request: {url: "x"}}
]' > "$TMPDIR_TEST/issues.json"
(cd "$TMPDIR_TEST" && run_scan > "$TMPDIR_TEST/scan.out" 2>&1)
[[ ! -e "$TMPDIR_TEST/PWNED" ]] || fail "issue title/body shell metacharacters were executed"
[[ -f "$TMPDIR_TEST/posts/1.json" ]] || fail "PipelineRun was not created"
posted="$(cat "$TMPDIR_TEST/posts/1.json")"
assert_eq "ai-spec-7" "$(jq -r .metadata.name <<<"$posted")" "PipelineRun name"
assert_eq "factory-automation" "$(jq -r .metadata.namespace <<<"$posted")" "PipelineRun namespace"
assert_eq "0" "$(jq -r '.metadata.annotations["factory-automation/retries"]' <<<"$posted")" "retries annotation"
assert_eq "ai-spec" "$(jq -r .spec.pipelineRef.name <<<"$posted")" "pipelineRef"
assert_eq "ai-spec-runner" "$(jq -r .spec.taskRunTemplate.serviceAccountName <<<"$posted")" "service account"
assert_eq "deadbeef" "$(jq -r '.spec.params[] | select(.name=="base-sha") | .value' <<<"$posted")" "base sha param"
assert_eq "main" "$(jq -r '.spec.params[] | select(.name=="base-branch") | .value' <<<"$posted")" "base branch param"
assert_eq "biellukasz/factory-payment-demo" "$(jq -r '.spec.params[] | select(.name=="repo-full-name") | .value' <<<"$posted")" "repo param"
assert_eq "7" "$(jq -r '.spec.params[] | select(.name=="issue-number") | .value' <<<"$posted")" "issue number param"
assert_eq "Fix \"PLN\" limit
\$(touch PWNED)" "$(jq -r '.spec.params[] | select(.name=="issue-title") | .value' <<<"$posted")" "issue title param verbatim"
assert_eq "Body with \`backticks\` and \$(touch PWNED)" "$(jq -r '.spec.params[] | select(.name=="issue-body") | .value' <<<"$posted")" "issue body param verbatim"
[[ "$(cat "$TMPDIR_TEST/posts"/*.json | jq -r .metadata.name)" != *"ai-spec-8"* ]] || fail "PR entry must be ignored"
assert_eq "1Gi" "$(jq -r '.spec.workspaces[0].volumeClaimTemplate.spec.resources.requests.storage' <<<"$posted")" "workspace size"
assert_eq "45m0s" "$(jq -r .spec.timeouts.pipeline <<<"$posted")" "pipeline timeout"
assert_eq "40m0s" "$(jq -r .spec.timeouts.tasks <<<"$posted")" "tasks timeout"
assert_eq "5m0s" "$(jq -r .spec.timeouts.finally <<<"$posted")" "finally timeout"
assert_contains "$(cat "$TMPDIR_TEST/calls.log")" "POST http://kube.test/apis/tekton.dev/v1/namespaces/factory-automation/pipelineruns" "kube POST"

# 2. skips when any PR exists for branch (open/closed/merged)
reset_case
printf '%s' '[{"head":{"ref":"ai/spec-7"},"state":"closed"}]' > "$TMPDIR_TEST/pulls.json"
printf '%s' '[{"number":7,"title":"x","body":null}]' > "$TMPDIR_TEST/issues.json"
run_scan > "$TMPDIR_TEST/scan.out" 2>&1
[[ ! -f "$TMPDIR_TEST/posts/1.json" ]] || fail "must skip issue with existing PR"
assert_contains "$(cat "$TMPDIR_TEST/scan.out")" "ai/spec-7" "skip log mentions branch"

# 3. skips when branch exists
reset_case
printf '%s' '[]' > "$TMPDIR_TEST/pulls.json"
printf '%s' '[{"number":7,"title":"x","body":null}]' > "$TMPDIR_TEST/issues.json"
printf '200' > "$TMPDIR_TEST/branch-7.code"
run_scan > "$TMPDIR_TEST/scan.out" 2>&1
[[ ! -f "$TMPDIR_TEST/posts/1.json" ]] || fail "must skip issue when branch exists"

# 4. skips existing succeeded or running run
for state in True Unknown; do
  reset_case
  printf '%s' '[]' > "$TMPDIR_TEST/pulls.json"
  printf '%s' '[{"number":7,"title":"x","body":null}]' > "$TMPDIR_TEST/issues.json"
  jq -n --arg s "$state" '{metadata:{annotations:{"factory-automation/retries":"0"}},status:{conditions:[{type:"Succeeded",status:$s}]}}' > "$TMPDIR_TEST/run-7.json"
  run_scan > "$TMPDIR_TEST/scan.out" 2>&1
  [[ ! -f "$TMPDIR_TEST/posts/1.json" ]] || fail "must skip existing $state run"
  [[ ! -f "$TMPDIR_TEST/deletes.log" ]] || fail "must not delete existing $state run"
done

# 5. failed run with retries 0 is deleted and recreated with retries 1
reset_case
printf '%s' '[]' > "$TMPDIR_TEST/pulls.json"
printf '%s' '[{"number":7,"title":"x","body":null}]' > "$TMPDIR_TEST/issues.json"
printf '%s' '{"metadata":{"annotations":{"factory-automation/retries":"0"}},"status":{"conditions":[{"type":"Succeeded","status":"False"}]}}' > "$TMPDIR_TEST/run-7.json"
run_scan > "$TMPDIR_TEST/scan.out" 2>&1
assert_contains "$(cat "$TMPDIR_TEST/deletes.log" 2>/dev/null || true)" "ai-spec-7" "failed run deleted"
assert_eq "1" "$(jq -r '.metadata.annotations["factory-automation/retries"]' "$TMPDIR_TEST/posts/1.json")" "retries incremented"

# 6. failed run at max retries is left alone
reset_case
printf '%s' '[]' > "$TMPDIR_TEST/pulls.json"
printf '%s' '[{"number":7,"title":"x","body":null}]' > "$TMPDIR_TEST/issues.json"
printf '%s' '{"metadata":{"annotations":{"factory-automation/retries":"3"}},"status":{"conditions":[{"type":"Succeeded","status":"False"}]}}' > "$TMPDIR_TEST/run-7.json"
run_scan > "$TMPDIR_TEST/scan.out" 2>&1
[[ ! -f "$TMPDIR_TEST/posts/1.json" ]] || fail "must not recreate after max retries"
[[ ! -f "$TMPDIR_TEST/deletes.log" ]] || fail "must not delete after max retries"

# 7. POST 409 with failed existing run follows retry path
reset_case
printf '%s' '[]' > "$TMPDIR_TEST/pulls.json"
printf '%s' '[{"number":7,"title":"x","body":null}]' > "$TMPDIR_TEST/issues.json"
printf '409' > "$TMPDIR_TEST/post.code.1"
printf '201' > "$TMPDIR_TEST/post.code.2"
touch "$TMPDIR_TEST/run-7-hidden-until-post"
printf '%s' '{"metadata":{"annotations":{"factory-automation/retries":"0"}},"status":{"conditions":[{"type":"Succeeded","status":"False"}]}}' > "$TMPDIR_TEST/run-7.json"
run_scan > "$TMPDIR_TEST/scan.out" 2>&1
assert_contains "$(cat "$TMPDIR_TEST/deletes.log" 2>/dev/null || true)" "ai-spec-7" "409 failed run deleted"
assert_eq "1" "$(jq -r '.metadata.annotations["factory-automation/retries"]' "$TMPDIR_TEST/posts/2.json")" "409 retry increment"

# 8. POST 409 with running existing run is skipped
reset_case
printf '%s' '[]' > "$TMPDIR_TEST/pulls.json"
printf '%s' '[{"number":7,"title":"x","body":null}]' > "$TMPDIR_TEST/issues.json"
printf '409' > "$TMPDIR_TEST/post.code.1"
touch "$TMPDIR_TEST/run-7-hidden-until-post"
printf '%s' '{"metadata":{"annotations":{"factory-automation/retries":"0"}},"status":{"conditions":[{"type":"Succeeded","status":"Unknown"}]}}' > "$TMPDIR_TEST/run-7.json"
run_scan > "$TMPDIR_TEST/scan.out" 2>&1
[[ ! -f "$TMPDIR_TEST/deletes.log" ]] || fail "409 running run must not be deleted"
[[ ! -f "$TMPDIR_TEST/posts/2.json" ]] || fail "409 running run must not be recreated"

echo "[PASS] scan-issues"
