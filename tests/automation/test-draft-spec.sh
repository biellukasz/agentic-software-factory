#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
source "$script_dir/lib.sh"

repo_root="$(cd "$script_dir/../.." && pwd)"
draft_script="$repo_root/infrastructure/automation/scripts/draft-spec.sh"

new_tmpdir
workspace="$TMPDIR_TEST/workspace"
mkdir -p "$workspace"

write_stub kagent-stub <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$TMPDIR_TEST/kagent-calls.log"
case "$*" in
  *"agent session create"*)
    echo '{"session":{"id":"abc"}}'
    ;;
  *"agent invoke"*)
    cat "$TMPDIR_TEST/kagent-response.txt"
    ;;
  *)
    echo "unexpected kagent args: $*" >&2
    exit 1
    ;;
esac
EOF

write_stub curl <<'EOF'
#!/usr/bin/env bash
url=""
out=""
while (( $# )); do
  case "$1" in
    -o) out="$2"; shift 2 ;;
    -H|--data-binary) shift 2 ;;
    -*) shift ;;
    *) url="$1"; shift ;;
  esac
done
printf '%s\n' "$url" >> "$TMPDIR_TEST/curl-calls.log"
content=""
case "$url" in
  *.sha256)
    if [[ -n "${FAKE_SHA_OVERRIDE:-}" ]]; then
      content="$(printf '%s  kagent-linux-arm64' "$FAKE_SHA_OVERRIDE")"
    else
      content="$(printf '%s  kagent-linux-arm64' "$(sha256sum "$TMPDIR_TEST/fake-kagent" | awk '{print $1}')")"
    fi
    ;;
  *kagent-linux-*)
    content="$(cat "$TMPDIR_TEST/fake-kagent")"
    ;;
  *)
    echo "unexpected curl url: $url" >&2
    exit 1
    ;;
esac
if [[ -n "$out" ]]; then
  printf '%s\n' "$content" > "$out"
else
  printf '%s\n' "$content"
fi
EOF

cp "$TMPDIR_TEST/bin/kagent-stub" "$TMPDIR_TEST/fake-kagent"
chmod +x "$TMPDIR_TEST/fake-kagent"

common_env=(env AGENT_NAME=ai-spec-7 ISSUE_NUMBER=7 WORKSPACE="$workspace" \
  KAGENT_API_URL=http://kagent.test KAGENT_NAMESPACE=kagent \
  KAGENT_CLI_DOWNLOAD_BASE=https://downloads.test)

reset_case() {
  rm -rf "$workspace"
  mkdir -p "$workspace"
  : > "$TMPDIR_TEST/kagent-calls.log"
  : > "$TMPDIR_TEST/curl-calls.log"
  rm -f "$TMPDIR_TEST/kagent-response.txt"
}

# 1. renders prompt, creates session and invocation, strips outer fence
reset_case
printf '%s' '```markdown
# Spec for PLN limit

## Scope

Limit 100000 grosze.

## Open questions

- Include 100000?
```' > "$TMPDIR_TEST/kagent-response.txt"
(cd "$TMPDIR_TEST" && env AGENT_NAME=ai-spec-7 ISSUE_NUMBER=7 WORKSPACE="$workspace" \
  KAGENT_API_URL=http://kagent.test KAGENT_NAMESPACE=kagent \
  KAGENT_BIN="$TMPDIR_TEST/bin/kagent-stub" \
  ISSUE_TITLE='Fix "PLN" limit $(touch PWNED)' \
  ISSUE_BODY='Accept 100000 with `backticks` and $(touch PWNED)' \
  bash "$draft_script")
[[ ! -e "$TMPDIR_TEST/PWNED" ]] || fail "issue text shell metacharacters executed"
prompt="$(cat "$workspace/out/prompt.md")"
assert_contains "$prompt" "issue #7" "prompt issue number"
assert_contains "$prompt" 'Fix "PLN" limit $(touch PWNED)' "prompt literal issue title"
assert_contains "$prompt" 'Accept 100000 with `backticks` and $(touch PWNED)' "prompt literal issue body"
assert_contains "$prompt" "brainstorming" "prompt mentions brainstorming"
assert_contains "$prompt" "Do not ask" "prompt forbids questions"
assert_contains "$prompt" "## Open questions" "prompt requires Open questions"
assert_contains "$prompt" "docs/specs/issue-7.md" "prompt target file"
raw="$(cat "$workspace/out/agent-response.txt")"
assert_contains "$raw" '```markdown' "raw response preserved"
spec="$(cat "$workspace/out/spec.md")"
assert_eq "# Spec for PLN limit

## Scope

Limit 100000 grosze.

## Open questions

- Include 100000?" "$spec" "outer fence stripped"
calls="$(cat "$TMPDIR_TEST/kagent-calls.log")"
assert_contains "$calls" "--api-url http://kagent.test --gateway-url http://kagent.test -n kagent agent session create --agent ai-spec-7 --request-id ai-spec-7 -o json" "session create args"
assert_contains "$calls" "--api-url http://kagent.test --gateway-url http://kagent.test -n kagent agent invoke --session abc --file $workspace/out/prompt.md" "invoke args"

# 2. CLI download verifies checksum and uses downloaded binary
reset_case
printf '%s' '# Downloaded spec' > "$TMPDIR_TEST/kagent-response.txt"
(cd "$TMPDIR_TEST" && "${common_env[@]}" KAGENT_ARCH_OVERRIDE=arm64 \
  ISSUE_TITLE=T ISSUE_BODY=B bash "$draft_script")
assert_eq "# Downloaded spec" "$(cat "$workspace/out/spec.md")" "spec from downloaded CLI"
assert_contains "$(cat "$TMPDIR_TEST/curl-calls.log")" "https://downloads.test/v1.1.0/kagent-linux-arm64.sha256" "checksum downloaded"

# 3. checksum mismatch fails before invoking kagent
reset_case
printf '%s' '# Never' > "$TMPDIR_TEST/kagent-response.txt"
if (cd "$TMPDIR_TEST" && FAKE_SHA_OVERRIDE=deadbeef "${common_env[@]}" KAGENT_ARCH_OVERRIDE=arm64 \
  ISSUE_TITLE=T ISSUE_BODY=B bash "$draft_script") \
  >"$TMPDIR_TEST/out.log" 2>"$TMPDIR_TEST/err.log"; then
  fail "checksum mismatch must fail"
fi
assert_contains "$(cat "$TMPDIR_TEST/err.log")" "checksum" "checksum error message"
[[ ! -f "$TMPDIR_TEST/kagent-calls.log" || ! -s "$TMPDIR_TEST/kagent-calls.log" ]] || fail "kagent must not be invoked after checksum mismatch"

# 3b. leading preamble before the first top-level heading is dropped
reset_case
printf '%s\n' 'Here is the final spec:' '' '# Real spec' '' 'Body' > "$TMPDIR_TEST/kagent-response.txt"
"${common_env[@]}" KAGENT_BIN="$TMPDIR_TEST/bin/kagent-stub" ISSUE_TITLE=T ISSUE_BODY=B \
  bash "$draft_script"
assert_eq "# Real spec

Body" "$(cat "$workspace/out/spec.md")" "preamble dropped"

# 4. empty response fails without writing spec.md
reset_case
printf '   \n\n  ' > "$TMPDIR_TEST/kagent-response.txt"
if "${common_env[@]}" KAGENT_BIN="$TMPDIR_TEST/bin/kagent-stub" ISSUE_TITLE=T ISSUE_BODY=B \
  bash "$draft_script" >"$TMPDIR_TEST/out.log" 2>"$TMPDIR_TEST/err.log"; then
  fail "empty response must fail"
fi
[[ ! -e "$workspace/out/spec.md" ]] || fail "empty response must not write spec.md"
[[ -f "$workspace/out/agent-response.txt" ]] || fail "raw empty response should be kept"

# 5. agent asking for input instead of a draft is rejected
reset_case
printf '%s\n' '# Spec' 'Body' 'Input required to continue this Session.' > "$TMPDIR_TEST/kagent-response.txt"
if "${common_env[@]}" KAGENT_BIN="$TMPDIR_TEST/bin/kagent-stub" ISSUE_TITLE=T ISSUE_BODY=B \
  bash "$draft_script" >"$TMPDIR_TEST/out.log" 2>"$TMPDIR_TEST/err.log"; then
  fail "input-required response must fail"
fi
[[ ! -e "$workspace/out/spec.md" ]] || fail "input-required response must not write spec.md"

echo "[PASS] draft-spec"
