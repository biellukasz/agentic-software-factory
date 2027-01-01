#!/usr/bin/env bash
set -euo pipefail

: "${AGENT_NAME:?AGENT_NAME is required}"
: "${ISSUE_NUMBER:?ISSUE_NUMBER is required}"
ISSUE_TITLE="${ISSUE_TITLE:-}"
ISSUE_BODY="${ISSUE_BODY:-}"
WORKSPACE="${WORKSPACE:-/workspace}"
KAGENT_API_URL="${KAGENT_API_URL:-http://kagent-controller.kagent.svc.cluster.local:8083}"
KAGENT_NAMESPACE="${KAGENT_NAMESPACE:-kagent}"
KAGENT_CLI_VERSION="${KAGENT_CLI_VERSION:-1.1.0}"
KAGENT_CLI_DOWNLOAD_BASE="${KAGENT_CLI_DOWNLOAD_BASE:-https://github.com/kagent-dev/kagent/releases/download}"

out_dir="${WORKSPACE}/out"
mkdir -p "$out_dir" "${WORKSPACE}/bin"

ensure_kagent() {
  if [[ -n "${KAGENT_BIN:-}" ]]; then
    [[ -x "$KAGENT_BIN" ]] || { echo "KAGENT_BIN is not executable: $KAGENT_BIN" >&2; exit 1; }
    return 0
  fi
  local arch bin download expected actual
  arch="${KAGENT_ARCH_OVERRIDE:-$(uname -m)}"
  case "$arch" in
    x86_64|amd64) arch=amd64 ;;
    aarch64|arm64) arch=arm64 ;;
    *) echo "unsupported architecture for kagent CLI: $arch" >&2; exit 1 ;;
  esac
  bin="${WORKSPACE}/bin/kagent"
  if [[ ! -x "$bin" ]]; then
    download="${KAGENT_CLI_DOWNLOAD_BASE}/v${KAGENT_CLI_VERSION}/kagent-linux-${arch}"
    curl -fsSL "$download" -o "$bin"
    curl -fsSL "${download}.sha256" -o "${bin}.sha256"
    expected="$(awk '{print $1}' "${bin}.sha256")"
    actual="$(sha256sum "$bin" | awk '{print $1}')"
    if [[ -z "$expected" || "$expected" != "$actual" ]]; then
      rm -f "$bin" "${bin}.sha256"
      echo "kagent CLI checksum mismatch for ${download}" >&2
      exit 1
    fi
    chmod +x "$bin"
  fi
  KAGENT_BIN="$bin"
}

ensure_kagent
prompt="${out_dir}/prompt.md"
raw="${out_dir}/agent-response.txt"
spec="${out_dir}/spec.md"
rm -f "$spec"

{
  printf '%s\n\n' "You are drafting a specification for GitHub issue #${ISSUE_NUMBER} in biellukasz/factory-payment-demo."
  printf '%s\n\n' "Use the brainstorming skill internally. Do not ask the user questions and do not stop for human review: nobody can answer during this automated run. Put every unresolved decision in a \"## Open questions\" section with concrete options and your recommendation."
  printf '%s\n\n' "Return only the final Markdown specification document for docs/specs/issue-${ISSUE_NUMBER}.md. Include sections for Context, Goals, Scope, Acceptance criteria, Boundary cases, and Open questions. Match the language of the issue."
  printf '## Issue title\n\n%s\n\n' "$ISSUE_TITLE"
  printf '## Issue body\n\n%s\n' "$ISSUE_BODY"
} > "$prompt"

create_json="$("$KAGENT_BIN" --api-url "$KAGENT_API_URL" --gateway-url "$KAGENT_API_URL" \
  -n "$KAGENT_NAMESPACE" \
  agent session create --agent "$AGENT_NAME" --request-id "ai-spec-${ISSUE_NUMBER}" -o json)"
session_id="$(jq -er .session.id <<<"$create_json")" || {
  echo "could not read session id from kagent response: ${create_json}" >&2
  exit 1
}

"$KAGENT_BIN" --api-url "$KAGENT_API_URL" --gateway-url "$KAGENT_API_URL" \
  -n "$KAGENT_NAMESPACE" \
  agent invoke --session "$session_id" --file "$prompt" > "$raw"

if grep -Fxq "Input required to continue this Session." "$raw"; then
  echo "agent asked for input instead of returning a spec draft" >&2
  exit 1
fi

awk '
{ lines[NR] = $0 }
END {
  first = 1
  while (first <= NR && lines[first] ~ /^[[:space:]]*$/) first++
  last = NR
  while (last >= first && lines[last] ~ /^[[:space:]]*$/) last--
  if (first > last) exit
  if (lines[first] ~ /^```/ && lines[last] ~ /^```[[:space:]]*$/) {
    first++
    last--
    while (first <= last && lines[first] ~ /^[[:space:]]*$/) first++
    while (last >= first && lines[last] ~ /^[[:space:]]*$/) last--
  }
  for (i = first; i <= last; i++) {
    if (lines[i] ~ /^# /) {
      first = i
      break
    }
  }
  for (i = first; i <= last; i++) print lines[i]
}' "$raw" > "$spec"

if [[ ! -s "$spec" ]]; then
  rm -f "$spec"
  echo "agent returned no spec content" >&2
  exit 1
fi
