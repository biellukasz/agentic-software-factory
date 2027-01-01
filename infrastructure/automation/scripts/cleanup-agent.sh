#!/usr/bin/env bash
set -euo pipefail

: "${AGENT_NAME:?AGENT_NAME is required}"
: "${SA_TOKEN_PATH:?SA_TOKEN_PATH is required}"
: "${SA_CA_PATH:?SA_CA_PATH is required}"

KAGENT_NAMESPACE="${KAGENT_NAMESPACE:-kagent}"
KUBE_API="${KUBE_API:-https://kubernetes.default.svc}"

api="${KUBE_API}/apis/api.kagent.dev/v1alpha3/namespaces/${KAGENT_NAMESPACE}/agents"
resp="$(mktemp)"
trap 'rm -f "$resp"' EXIT

code="$(curl -sS --cacert "$SA_CA_PATH" \
  -H "Authorization: Bearer $(cat "$SA_TOKEN_PATH")" \
  -o "$resp" -w '%{http_code}' \
  -X DELETE "${api}/${AGENT_NAME}" 2>/dev/null || true)"

case "$code" in
  200|202|204) echo "deleted agent ${AGENT_NAME}" ;;
  404) echo "agent ${AGENT_NAME} already absent" ;;
  *) echo "cleanup of agent ${AGENT_NAME} skipped (HTTP ${code:-error})" ;;
esac
exit 0
