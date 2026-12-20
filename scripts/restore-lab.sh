#!/usr/bin/env bash
source "$(dirname -- "$0")/lab.sh" || exit 2
[[ $# == 0 ]] || stop "Usage: restore-lab.sh"
preflight
require_target
read_release
require_release
dir="$root/labs/01-network-policies"

# Only apply the allowlisted baseline. FI-002 is deliberately excluded.
for file in 01-namespaces 03-default-deny 04-allow-dns 05-allow-git; do
    lab_kubectl apply -f "$dir/$file.yaml"
done
lab_kubectl -n factory-builders get networkpolicy -o json |
    jq -e '([.items[].metadata.name] | sort) == ["allow-dns","allow-git","default-deny-egress"]' >/dev/null ||
    stop "Unexpected builder policy. Review it before starting workloads."
lab_kubectl apply -f "$dir/02-workloads.yaml"
lab_kubectl -n factory-internal rollout status deployment/mock-git --timeout=180s --request-timeout=200s
lab_kubectl -n factory-reviewers rollout status deployment/mock-reviewer --timeout=180s --request-timeout=200s
lab_kubectl -n factory-builders wait --for=condition=Ready pod/mock-builder --timeout=180s --request-timeout=200s
