#!/usr/bin/env bash
source "$(dirname -- "$0")/lab.sh" || exit 2
[[ $# == 0 ]] || stop "Usage: verify.sh"
preflight
require_target
read_release
require_release

# Use a longer request timeout for watches than for individual API reads.
lab_kubectl wait --request-timeout=200s --timeout=180s --for=condition=Ready nodes --all
lab_kubectl get nodes -o json | jq -e --arg version "$KUBERNETES_VERSION" --arg name "$cluster" '
    (.items | length == 4) and
    all(.items[]; .status.nodeInfo.kubeletVersion == $version) and
    ([.items[] | select(.metadata.labels | has("node-role.kubernetes.io/control-plane"))
        | .metadata.name] == [$name + "-control-plane"]) and
    ([.items[] | select(.metadata.labels | has("node-role.kubernetes.io/control-plane") | not)
        | .metadata.labels.workload] | sort == ["applications","factory","platform"])
' >/dev/null || stop "Expected one control plane and three labeled workers on $KUBERNETES_VERSION"

for resource in daemonset/cilium daemonset/cilium-envoy deployment/cilium-operator \
                deployment/coredns deployment/hubble-relay deployment/hubble-ui; do
    lab_kubectl -n kube-system rollout status "$resource" --timeout=120s --request-timeout=140s
    lab_kubectl -n kube-system get "$resource" -o json | jq -e '
        if .kind == "DaemonSet" then .status.numberReady == 4
        else .spec.replicas > 0 and .status.readyReplicas == .spec.replicas end
    ' >/dev/null || stop "Insufficient ready replicas for $resource"
done
lab_kubectl -n kube-system get service hubble-relay hubble-ui
echo "[PASS] Lab topology, Cilium release and system workloads are ready."
