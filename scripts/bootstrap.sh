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
    # Keep the Helm index and chart independent of the user's repository cache.
    (
        workdir="$(mktemp -d)"
        trap 'rm -rf -- "$workdir"' EXIT
        export HELM_CACHE_HOME="$workdir/cache" HELM_REPOSITORY_CACHE="$workdir/repository"
        mkdir -p "$HELM_REPOSITORY_CACHE"
        helm pull cilium --repo https://helm.cilium.io/ --version "$CILIUM_VERSION" --destination "$workdir"
        lab_helm install cilium "$workdir/cilium-$CILIUM_VERSION.tgz" \
            --values "$root/infrastructure/cilium/values.yaml" --wait --timeout 10m
    )
else
    require_release
    echo "Keeping the existing Cilium release unchanged."
fi
exec "$root/scripts/verify.sh"
