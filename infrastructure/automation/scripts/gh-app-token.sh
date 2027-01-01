#!/usr/bin/env bash
set -euo pipefail

: "${GITHUB_APP_ID:?GITHUB_APP_ID is required}"
: "${GITHUB_APP_INSTALLATION_ID:?GITHUB_APP_INSTALLATION_ID is required}"
: "${GITHUB_APP_PRIVATE_KEY:?GITHUB_APP_PRIVATE_KEY is required}"

GITHUB_API_URL="${GITHUB_API_URL:-https://api.github.com}"
GITHUB_APP_ID="$(printf '%s' "$GITHUB_APP_ID" | tr -d '[:space:]')"
GITHUB_APP_INSTALLATION_ID="$(printf '%s' "$GITHUB_APP_INSTALLATION_ID" | tr -d '[:space:]')"

b64url() {
  openssl base64 -A | tr '+/' '-_' | tr -d '='
}

key_file="$(mktemp)"
trap 'rm -f "$key_file"' EXIT
printf '%s\n' "$GITHUB_APP_PRIVATE_KEY" > "$key_file"

now="$(date +%s)"
header="$(printf '{"alg":"RS256","typ":"JWT"}' | b64url)"
payload="$(printf '{"iat":%s,"exp":%s,"iss":"%s"}' "$((now - 60))" "$((now + 540))" "$GITHUB_APP_ID" | b64url)"
signature="$(printf '%s.%s' "$header" "$payload" | openssl dgst -sha256 -sign "$key_file" | b64url)"

curl -fsS -X POST \
  -H "Authorization: Bearer ${header}.${payload}.${signature}" \
  -H "Accept: application/vnd.github+json" \
  "${GITHUB_API_URL}/app/installations/${GITHUB_APP_INSTALLATION_ID}/access_tokens" |
  jq -er .token
