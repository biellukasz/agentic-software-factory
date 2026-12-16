# Shared by the Bash lifecycle commands. Never activate implicitly.
set -euo pipefail
umask 077
root=$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
cluster=ai-factory
context="kind-$cluster"
config="$root/kubeconfigs/local.yaml"
source "$root/versions.env"

stop() { printf 'ERROR: %s\n' "$*" >&2; exit 2; }

preflight() {
    # Prevent external provider and connection overrides from rerouting the lab.
    export KIND_EXPERIMENTAL_PROVIDER=docker
    unset DOCKER_HOST HELM_KUBEAPISERVER HELM_KUBETOKEN HELM_KUBECAFILE \
        HELM_KUBEINSECURE_SKIP_TLS_VERIFY HELM_KUBETLS_SERVER_NAME HELM_DRIVER
    "$root/scripts/doctor.sh"
    names=$(kind get clusters) || stop "Cannot enumerate local kind clusters"
    exists=false
    if grep -Fxq "$cluster" <<< "$names"; then exists=true; fi
}

lab_kubectl() {
    kubectl --kubeconfig "$config" --context "$context" --request-timeout=30s "$@"
}

lab_helm() {
    helm --kubeconfig "$config" --kube-context "$context" -n kube-system "$@"
}

require_target() {
    [[ $exists == true && -s $config ]] || stop "Missing cluster or dedicated kubeconfig"
    # Compare canonical configs, including the CA, without printing credentials.
    local expected actual
    expected=$(kind get kubeconfig --name "$cluster" |
        kubectl --kubeconfig /dev/stdin config view --raw -o json | jq -ceS .) ||
        stop "Cannot read kind credentials. Check that the nodes are running."
    actual=$(kubectl --kubeconfig "$config" config view --raw -o json | jq -ceS .) ||
        stop "Cannot read the dedicated kubeconfig"
    [[ $actual == "$expected" ]] || stop "Kubeconfig differs from the selected kind cluster"
}

read_release() {
    release=$(lab_helm list --filter '^cilium$' -o json |
        jq -ce 'if type == "array" and length <= 1 then . else error("unexpected release list") end') ||
        stop "Cannot determine Cilium release state"
}

require_release() {
    jq -e --arg chart "cilium-$CILIUM_VERSION" \
        '.[0].status == "deployed" and .[0].chart == $chart' <<< "$release" >/dev/null ||
        stop "Expected deployed cilium-$CILIUM_VERSION. Inspect Helm history before proceeding."
}
