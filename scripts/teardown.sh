#!/usr/bin/env bash
source "$(dirname -- "$0")/lab.sh" || exit 2
[[ $# == 2 && $1 == --confirm && $2 == "$cluster" ]] ||
    stop "Deletion destroys lab data. To confirm, run teardown.sh --confirm $cluster"
preflight
if [[ $exists == false ]]; then
    [[ ! -e $config ]] || stop "No matching cluster. Leaving the existing kubeconfig untouched."
    echo "Cluster already absent."
    exit 0
fi
require_target
kind delete cluster --name "$cluster" --kubeconfig "$config"
# kind may leave an empty config file behind.
if [[ -f $config && ! -L $config ]]; then
    kubectl --kubeconfig "$config" config view -o json |
        jq -e '([.contexts, .users, .clusters] | all(length == 0))' >/dev/null ||
        stop "Unexpected entries remain. Inspect the lab kubeconfig."
    rm -- "$config"
fi
