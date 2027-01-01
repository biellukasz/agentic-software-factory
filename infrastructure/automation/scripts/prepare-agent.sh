#!/usr/bin/env bash
set -euo pipefail

: "${AGENT_NAME:?AGENT_NAME is required}"
: "${REPO_URL:?REPO_URL is required}"
: "${BASE_SHA:?BASE_SHA is required}"
: "${SA_TOKEN_PATH:?SA_TOKEN_PATH is required}"
: "${SA_CA_PATH:?SA_CA_PATH is required}"

KAGENT_NAMESPACE="${KAGENT_NAMESPACE:-kagent}"
AGENT_TEMPLATE="${AGENT_TEMPLATE:-spec-writer}"
KUBE_API="${KUBE_API:-https://kubernetes.default.svc}"
READY_TIMEOUT_SECONDS="${READY_TIMEOUT_SECONDS:-180}"
POLL_SECONDS="${POLL_SECONDS:-5}"

api="${KUBE_API}/apis/api.kagent.dev/v1alpha3/namespaces/${KAGENT_NAMESPACE}/agents"
req="$(mktemp)"
resp="$(mktemp)"
trap 'rm -f "$req" "$resp"' EXIT

kube_curl() {
  local out="$1"
  shift
  curl -sS --cacert "$SA_CA_PATH" \
    -H "Authorization: Bearer $(cat "$SA_TOKEN_PATH")" \
    -o "$out" -w '%{http_code}' "$@"
}

code="$(kube_curl "$resp" "${api}/${AGENT_NAME}")"
if [[ "$code" == "200" ]]; then
  echo "replacing existing agent ${AGENT_NAME}"
  delete_code="$(kube_curl "$resp" -X DELETE "${api}/${AGENT_NAME}")"
  case "$delete_code" in
    200|202|204|404) ;;
    *) echo "failed to delete existing agent ${AGENT_NAME}: HTTP ${delete_code}" >&2; exit 1 ;;
  esac
elif [[ "$code" != "404" ]]; then
  echo "unexpected GET agent ${AGENT_NAME}: HTTP ${code}" >&2
  exit 1
fi

jq -n \
  --arg name "$AGENT_NAME" \
  --arg namespace "$KAGENT_NAMESPACE" \
  --arg template "$AGENT_TEMPLATE" \
  --arg url "$REPO_URL" \
  --arg ref "$BASE_SHA" '
  {
    apiVersion: "api.kagent.dev/v1alpha3",
    kind: "Agent",
    metadata: {
      name: $name,
      namespace: $namespace,
      labels: {"app.kubernetes.io/part-of": "ai-spec-automation"}
    },
    spec: {
      harnessRef: {name: "kagent-default"},
      template: {ref: {name: $template}},
      workspace: {repositories: [{url: $url, ref: $ref}]}
    }
  }' > "$req"

code="$(kube_curl "$resp" -X POST \
  -H "Content-Type: application/json" \
  --data-binary "@${req}" \
  "$api")"
case "$code" in
  200|201|202) ;;
  *) echo "failed to create agent ${AGENT_NAME}: HTTP ${code}: $(cat "$resp")" >&2; exit 1 ;;
esac

deadline=$((SECONDS + READY_TIMEOUT_SECONDS))
while true; do
  code="$(kube_curl "$resp" "${api}/${AGENT_NAME}")"
  if [[ "$code" == "200" ]] && jq -e '
    (.status.conditions // []) | any(.type == "Ready" and .status == "True")
  ' "$resp" >/dev/null; then
    echo "agent ${AGENT_NAME} is Ready"
    exit 0
  fi
  if (( SECONDS >= deadline )); then
    message="$(jq -r '[.status.conditions[]?.message // empty] | join("; ")' "$resp" 2>/dev/null || true)"
    echo "agent ${AGENT_NAME} did not become Ready within ${READY_TIMEOUT_SECONDS}s: ${message}" >&2
    exit 1
  fi
  sleep "$POLL_SECONDS"
done
