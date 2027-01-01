#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
source "$script_dir/lib.sh"

repo_root="$(cd "$script_dir/../.." && pwd)"
prepare_script="$repo_root/infrastructure/automation/scripts/prepare-agent.sh"
cleanup_script="$repo_root/infrastructure/automation/scripts/cleanup-agent.sh"

new_tmpdir
printf 'test-token\n' > "$TMPDIR_TEST/token"
printf 'test-ca\n' > "$TMPDIR_TEST/ca.crt"

write_stub curl <<'EOF'
#!/usr/bin/env bash
method=GET
out=""
data=""
url=""
while (( $# )); do
  case "$1" in
    -X) method="$2"; shift 2 ;;
    -o) out="$2"; shift 2 ;;
    --data-binary) data="$2"; shift 2 ;;
    -H|--cacert) shift 2 ;;
    *) url="$1"; shift ;;
  esac
done
printf '%s %s\n' "$method" "$url" >> "$TMPDIR_TEST/calls.log"
body='{}'
code=200
agent_url="http://kube.test/apis/api.kagent.dev/v1alpha3/namespaces/kagent/agents/ai-spec-7"
case "$CASE:$method $url" in
  create:GET\ "$agent_url")
    if [[ -f "$TMPDIR_TEST/get1" ]]; then
      body='{"status":{"conditions":[{"type":"Ready","status":"True","message":"ready"}]}}'
    else
      touch "$TMPDIR_TEST/get1"
      code=404
      body='{"kind":"Status","message":"not found"}'
    fi
    ;;
  create:POST\ http://kube.test/apis/api.kagent.dev/v1alpha3/namespaces/kagent/agents)
    [[ "$data" == @* ]] && cp "${data#@}" "$TMPDIR_TEST/posted.json"
    code=201
    ;;
  replace:GET\ "$agent_url")
    body='{"status":{"conditions":[{"type":"Ready","status":"True"}]}}'
    ;;
  replace:DELETE\ "$agent_url")
    code=200
    ;;
  replace:POST\ http://kube.test/apis/api.kagent.dev/v1alpha3/namespaces/kagent/agents)
    [[ "$data" == @* ]] && cp "${data#@}" "$TMPDIR_TEST/posted.json"
    code=201
    ;;
  timeout:GET\ "$agent_url")
    if [[ -f "$TMPDIR_TEST/get1" ]]; then
      body='{"status":{"conditions":[{"type":"Ready","status":"False","message":"preparation failed: image pull"}]}}'
    else
      touch "$TMPDIR_TEST/get1"
      code=404
    fi
    ;;
  timeout:POST\ http://kube.test/apis/api.kagent.dev/v1alpha3/namespaces/kagent/agents)
    code=201
    ;;
  cleanup:DELETE\ "$agent_url")
    code=204
    ;;
  cleanup404:DELETE\ "$agent_url")
    code=404
    body='{"kind":"Status","message":"not found"}'
    ;;
esac
if [[ -n "$out" ]]; then
  printf '%s' "$body" > "$out"
else
  printf '%s' "$body"
fi
printf '%s' "$code"
EOF

common_env=(env KUBE_API=http://kube.test SA_TOKEN_PATH="$TMPDIR_TEST/token" SA_CA_PATH="$TMPDIR_TEST/ca.crt")

# creates Agent from template with pinned workspace ref
: > "$TMPDIR_TEST/calls.log"
rm -f "$TMPDIR_TEST/get1" "$TMPDIR_TEST/posted.json"
CASE=create "${common_env[@]}" AGENT_NAME=ai-spec-7 REPO_URL=https://github.com/biellukasz/factory-payment-demo.git \
  BASE_SHA=abc123 POLL_SECONDS=0 READY_TIMEOUT_SECONDS=5 bash "$prepare_script"
posted="$(cat "$TMPDIR_TEST/posted.json")"
assert_eq "spec-writer" "$(jq -r .spec.template.ref.name <<<"$posted")" "agent template ref"
assert_eq "kagent-default" "$(jq -r .spec.harnessRef.name <<<"$posted")" "harness ref"
assert_eq "{\"url\":\"https://github.com/biellukasz/factory-payment-demo.git\",\"ref\":\"abc123\"}" \
  "$(jq -c '.spec.workspace.repositories[0]' <<<"$posted")" "pinned workspace repository"
assert_eq "ai-spec-7" "$(jq -r .metadata.name <<<"$posted")" "agent name"

# replaces an existing agent
: > "$TMPDIR_TEST/calls.log"
rm -f "$TMPDIR_TEST/posted.json"
CASE=replace "${common_env[@]}" AGENT_NAME=ai-spec-7 REPO_URL=https://github.com/biellukasz/factory-payment-demo.git \
  BASE_SHA=abc123 POLL_SECONDS=0 READY_TIMEOUT_SECONDS=5 bash "$prepare_script"
calls="$(cat "$TMPDIR_TEST/calls.log")"
assert_contains "$calls" "DELETE http://kube.test/apis/api.kagent.dev/v1alpha3/namespaces/kagent/agents/ai-spec-7" "existing agent deleted"
[[ -f "$TMPDIR_TEST/posted.json" ]] || fail "agent was not recreated after delete"

# timeout when agent never becomes Ready
: > "$TMPDIR_TEST/calls.log"
rm -f "$TMPDIR_TEST/get1"
if CASE=timeout "${common_env[@]}" AGENT_NAME=ai-spec-7 REPO_URL=https://github.com/biellukasz/factory-payment-demo.git \
  BASE_SHA=abc123 POLL_SECONDS=0 READY_TIMEOUT_SECONDS=0 bash "$prepare_script" \
  >"$TMPDIR_TEST/timeout.out" 2>"$TMPDIR_TEST/timeout.err"; then
  fail "prepare-agent should fail when agent is not Ready"
fi
err="$(cat "$TMPDIR_TEST/timeout.err")"
assert_contains "$err" "ai-spec-7" "timeout error names the agent"
assert_contains "$err" "preparation failed: image pull" "timeout error includes conditions message"

# cleanup deletes the agent
: > "$TMPDIR_TEST/calls.log"
CASE=cleanup "${common_env[@]}" AGENT_NAME=ai-spec-7 bash "$cleanup_script" >/dev/null
assert_contains "$(cat "$TMPDIR_TEST/calls.log")" "DELETE http://kube.test/apis/api.kagent.dev/v1alpha3/namespaces/kagent/agents/ai-spec-7" "cleanup DELETE"

# cleanup ignores 404
: > "$TMPDIR_TEST/calls.log"
CASE=cleanup404 "${common_env[@]}" AGENT_NAME=ai-spec-7 bash "$cleanup_script" >/dev/null

echo "[PASS] agent-lifecycle"
