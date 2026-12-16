#!/usr/bin/env bash
# Read-only preflight. Never source activate.sh here: that would mask a wrong target.
set -uo pipefail
root=$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P) || exit 2
config="$root/kubeconfigs/local.yaml"
context=kind-ai-factory
errors=0

pass() { printf '[PASS] %s\n' "$*"; }
fail() { printf '[FAIL] %s\n' "$*" >&2; errors=$((errors + 1)); }

printf 'Agentic Software Factory — environment doctor\n'
if [[ ${FACTORY_HOME:-} != "$root" || ${FACTORY_CLUSTER:-} != ai-factory ||
      ${KUBECONFIG:-} != "$config" || -z ${DOCKER_CONTEXT:-} ]]; then
    fail "Unexpected environment. Run source ./activate.sh from the repository root."
    exit 2
fi
pass "Dedicated kubeconfig path"
source "$root/versions.env" || exit 2

check_pin() {
    local tool=$1 actual=$2 expected=$3
    if [[ -n $actual && $actual == "$expected" ]]; then
        pass "$tool $actual"
    else
        fail "$tool expected $expected, found ${actual:-unknown}"
    fi
}

check_docker() {
    local endpoint server
    endpoint=$(docker context inspect "$DOCKER_CONTEXT" --format '{{.Endpoints.docker.Host}}' 2>/dev/null) || {
        fail "Cannot inspect Docker context $DOCKER_CONTEXT"; return
    }
    if [[ $endpoint != unix:///* ]]; then
        fail "Docker context must use a local Unix socket"; return
    fi
    server=$(docker --context "$DOCKER_CONTEXT" version --format '{{.Server.Version}}' 2>/dev/null) || {
        fail "Docker daemon unavailable for $DOCKER_CONTEXT. Check the engine and socket permissions."; return
    }
    pass "Docker server $server ($DOCKER_CONTEXT)"
}

check_config() {
    if [[ -L $config || -L $root/kubeconfigs ]]; then
        fail "Use a dedicated kubeconfig without symlinks"; return
    fi
    if [[ ! -e $config ]]; then
        printf '[INFO] No lab kubeconfig yet. Only pre-creation checks apply.\n'
        return
    fi
    if [[ ! -f $config || ! -s $config || ! -r $config ]]; then
        fail "Lab kubeconfig is empty or unreadable"; return
    fi
    # Inspect local metadata only. Never invoke a Kubernetes API operation.
    if kubectl --kubeconfig "$config" config view -o json 2>/dev/null |
        jq -e --arg ctx "$context" '
            .["current-context"] == $ctx and
            (.contexts | length == 1) and .contexts[0].name == $ctx and
            (.clusters | length == 1) and .clusters[0].name == .contexts[0].context.cluster and
            (.clusters[0].cluster.server | test("^https://127[.]0[.]0[.]1:[0-9]+$"))
        ' >/dev/null 2>&1; then
        pass "Single lab context and loopback API endpoint"
    else
        fail "Expected only $context and its loopback cluster in the lab kubeconfig"
    fi
}

for tool in docker jq kind kubectl helm; do
    command -v "$tool" >/dev/null || fail "Missing dependency: $tool"
done
if (( errors )); then exit 2; fi

check_docker
if version=$(jq --version); then pass "$version"; else fail "Cannot run jq"; fi
if version=$(kind version); then
    version=${version#kind }
    check_pin kind "${version%% *}" "$KIND_VERSION"
else fail "Cannot run kind"; fi
if version=$(helm version --short); then
    check_pin helm "${version%%+*}" "$HELM_VERSION"
else fail "Cannot run helm"; fi
if version=$(kubectl version --client -o json | jq -er '.clientVersion.gitVersion'); then
    check_pin kubectl "$version" "$KUBECTL_VERSION"
else fail "Cannot read kubectl client version"; fi
check_config
if (( errors )); then
    printf 'Preflight stopped with %d error(s).\n' "$errors" >&2
    exit 2
fi
printf 'Local prerequisites passed. Cluster readiness was not tested.\n'
