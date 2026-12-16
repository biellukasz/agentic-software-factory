#!/usr/bin/env bash
# Source this file in Bash or Zsh. Keep shell options and cwd unchanged.
if [ -n "${ZSH_VERSION:-}" ]; then
    case $ZSH_EVAL_CONTEXT in
        *:file) _asf_source=${(%):-%x} ;;
        *) echo "Use source ./activate.sh" >&2; exit 2 ;;
    esac
elif [ -n "${BASH_VERSION:-}" ]; then
    if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
        echo "Use source ./activate.sh" >&2
        exit 2
    fi
    _asf_source=${BASH_SOURCE[0]}
else
    echo "Source activate.sh in Bash or Zsh" >&2
    return 2
fi

_asf_activate() {
    local root context
    root=$(CDPATH= cd -- "$(dirname -- "$1")" && pwd -P) || return 2
    if [[ $root == *:* || ! -r "$root/versions.env" ]]; then
        echo "Check the repository path (no colons) and versions.env" >&2
        return 2
    fi
    context=${FACTORY_DOCKER_CONTEXT:-}
    if [[ -z $context ]]; then
        case $OSTYPE in
            darwin*) context=desktop-linux ;;
            *) context=default ;;
        esac
    fi

    source "$root/versions.env" || return 2
    export KIND_VERSION KUBECTL_VERSION HELM_VERSION KUBERNETES_VERSION CILIUM_VERSION
    export FACTORY_HOME="$root" FACTORY_CLUSTER=ai-factory
    export KUBECONFIG="$root/kubeconfigs/local.yaml"
    export DOCKER_CONTEXT="$context"
    case ":$PATH:" in
        *":$root/bin:"*) ;;
        *) export PATH="$root/bin:$PATH" ;;
    esac
    printf 'Lab: %s\nKubeconfig: %s\nDocker context: %s\n' "$root" "$KUBECONFIG" "$context"
}

if ! _asf_activate "$_asf_source"; then
    unset -f _asf_activate
    unset _asf_source
    return 2
fi
unset -f _asf_activate
unset _asf_source
