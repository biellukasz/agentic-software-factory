#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
source "$script_dir/lib.sh"

repo_root="$(cd "$script_dir/../.." && pwd)"
token_script="$repo_root/infrastructure/automation/scripts/gh-app-token.sh"

new_tmpdir

# Missing env must fail before curling anything.
write_stub curl <<'EOF'
#!/usr/bin/env bash
touch "$TMPDIR_TEST/curl-called"
echo '{"token":"should-not-happen"}'
EOF
if env -u GITHUB_APP_ID GITHUB_APP_INSTALLATION_ID=4242 GITHUB_APP_PRIVATE_KEY=x \
  bash "$token_script" >"$TMPDIR_TEST/missing.out" 2>"$TMPDIR_TEST/missing.err"; then
  fail "missing GITHUB_APP_ID should fail"
fi
[[ ! -e "$TMPDIR_TEST/curl-called" ]] || fail "curl was called with missing env"

# Real RSA key for JWT verification.
openssl genrsa -out "$TMPDIR_TEST/key.pem" 2048 2>/dev/null
export GITHUB_APP_PRIVATE_KEY="$(cat "$TMPDIR_TEST/key.pem")"
export GITHUB_APP_ID=$'1234\n'
export GITHUB_APP_INSTALLATION_ID=$'4242\n'
export GITHUB_API_URL="http://gh.example"

write_stub curl <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$@" > "$TMPDIR_TEST/curl-args"
while IFS= read -r arg; do
  case "$arg" in
    "Authorization: Bearer "*) printf '%s' "${arg#Authorization: Bearer }" > "$TMPDIR_TEST/jwt" ;;
  esac
done < "$TMPDIR_TEST/curl-args"
echo '{"token":"ghs_test"}'
EOF

token="$(bash "$token_script")"
assert_eq "ghs_test" "$token" "installation token output"

args="$(cat "$TMPDIR_TEST/curl-args")"
assert_contains "$args" "POST" "curl must use POST"
assert_contains "$args" "http://gh.example/app/installations/4242/access_tokens" "installation token URL"

jwt="$(cat "$TMPDIR_TEST/jwt")"
[[ -n "$jwt" ]] || fail "missing Authorization Bearer token"
IFS='.' read -r header payload signature <<< "$jwt"
[[ -n "$header" && -n "$payload" && -n "$signature" ]] || fail "malformed JWT: $jwt"

header_json="$(b64url_decode "$header")"
payload_json="$(b64url_decode "$payload")"
assert_eq "RS256" "$(jq -r .alg <<<"$header_json")" "JWT header alg"
assert_eq "1234" "$(jq -r .iss <<<"$payload_json")" "JWT iss claim"

now="$(date +%s)"
iat="$(jq -r .iat <<<"$payload_json")"
exp="$(jq -r .exp <<<"$payload_json")"
(( iat >= now - 65 && iat <= now - 55 )) || fail "JWT iat not ~now-60: $iat (now $now)"
(( exp >= now + 535 && exp <= now + 545 )) || fail "JWT exp not ~now+540: $exp (now $now)"

b64url_decode "$signature" > "$TMPDIR_TEST/sig.bin"
openssl rsa -in "$TMPDIR_TEST/key.pem" -pubout -out "$TMPDIR_TEST/pub.pem" 2>/dev/null
verify="$(printf '%s.%s' "$header" "$payload" | openssl dgst -sha256 -verify "$TMPDIR_TEST/pub.pem" -signature "$TMPDIR_TEST/sig.bin" 2>&1)"
assert_contains "$verify" "Verified OK" "JWT signature must verify"

echo "[PASS] gh-app-token"
