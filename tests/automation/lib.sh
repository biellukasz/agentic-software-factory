#!/usr/bin/env bash
set -euo pipefail

fail() {
  echo "FAIL: $*" >&2
  exit 1
}

assert_eq() {
  local expected="$1" actual="$2" message="$3"
  [[ "$expected" == "$actual" ]] || fail "$message: expected [$expected], got [$actual]"
}

assert_contains() {
  local haystack="$1" needle="$2" message="$3"
  [[ "$haystack" == *"$needle"* ]] || fail "$message: missing [$needle] in [$haystack]"
}

new_tmpdir() {
  TMPDIR_TEST="$(mktemp -d "${TMPDIR:-/tmp}/asf-automation-test.XXXXXX")"
  export TMPDIR_TEST
  trap 'rm -rf "$TMPDIR_TEST"' EXIT
  mkdir -p "$TMPDIR_TEST/bin"
  export PATH="$TMPDIR_TEST/bin:$PATH"
}

write_stub() {
  local name="$1"
  cat > "$TMPDIR_TEST/bin/$name"
  chmod +x "$TMPDIR_TEST/bin/$name"
}

b64url_decode() {
  local s="${1//-/+}"
  s="${s//_//}"
  while (( ${#s} % 4 != 0 )); do s+="="; done
  printf '%s' "$s" | openssl base64 -d -A
}
