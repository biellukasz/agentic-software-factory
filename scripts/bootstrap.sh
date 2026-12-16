#!/usr/bin/env bash
source "$(dirname -- "$0")/lab.sh" || exit 2
[[ $# == 0 ]] || stop "Usage: bootstrap.sh"
preflight

if [[ $exists == false ]]; then
    [[ ! -e $config ]] || stop "Cluster missing but kubeconfig exists. Inspect it before retrying."
    mkdir -p "$root/kubeconfigs"
    kind create cluster --name "$cluster" --config "$root/clusters/kind-config.yaml" \
        --image "kindest/node:$KUBERNETES_VERSION" --kubeconfig "$config" --retain
    exists=true
else
    echo "Reusing $cluster. Existing nodes will not be replaced."
fi

require_target
lab_kubectl get --raw=/readyz >/dev/null || stop "API server is not ready"
read_release
if [[ $release == '[]' ]]; then
    # Node readiness depends on the network plugin.
    lab_helm install cilium cilium --repo https://helm.cilium.io/ \
        --version "$CILIUM_VERSION" --values "$root/infrastructure/cilium/values.yaml" \
        --wait --timeout 5m
else
    require_release
    echo "Keeping the existing Cilium release unchanged."
fi
exec "$root/scripts/verify.sh"
