#!/usr/bin/env bash
# Negative tests must stop before any infrastructure command.
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd -P)
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
mkdir "$tmp/scripts"
cp "$root"/scripts/*.sh "$tmp/scripts/"
cp "$root/versions.env" "$tmp/"
for tool in helm docker kubectl kind; do
    printf '#!/bin/sh\ntouch "%s/called"\nexit 99\n' "$tmp" > "$tmp/$tool"
    chmod +x "$tmp/$tool"
done
export PATH="$tmp:$PATH" FACTORY_HOME="$tmp" FACTORY_CLUSTER=ai-factory DOCKER_CONTEXT=default
export KUBECONFIG="$tmp/kubeconfigs/local.yaml"
expect_refusal() {
    local rc=0
    "$@" >/dev/null 2>&1 || rc=$?
    [[ $rc == 2 && ! -e "$tmp/called" ]] || {
        echo "Unexpected result for $* (exit $rc)" >&2
        exit 1
    }
}
expect_refusal "$tmp/scripts/teardown.sh"
expect_refusal "$tmp/scripts/teardown.sh" --confirm another-cluster
expect_refusal "$tmp/scripts/bootstrap.sh" --name other
expect_refusal "$tmp/scripts/verify.sh" --context other
KUBECONFIG=/dev/null expect_refusal "$tmp/scripts/bootstrap.sh"
KUBECONFIG=/dev/null expect_refusal "$tmp/scripts/teardown.sh" --confirm ai-factory
expect_refusal env -u KUBECONFIG "$tmp/scripts/verify.sh"
echo "[PASS] Seven invalid invocations stopped before infrastructure access."
