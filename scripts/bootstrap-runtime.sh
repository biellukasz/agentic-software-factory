#!/usr/bin/env bash
source "$(dirname -- "$0")/lab.sh" || exit 2
[[ $# == 0 ]] || stop "Usage: bootstrap-runtime.sh"
preflight
require_target

export KUBECONFIG="$config"
key_file="$HOME/.config/asf/openrouter.key"
runtime_dir="$root/infrastructure/kagent"
expected_version=1.1.0

[[ -r $key_file && -s $key_file ]] || stop "Missing OpenRouter key file: $key_file"
command -v kagent >/dev/null || stop "Install kagent CLI v$expected_version"
kagent version --client | jq -e --arg version "$expected_version" \
    '.kagent_version == $version' >/dev/null || stop "Expected kagent CLI v$expected_version"

certificate_apis=$(lab_kubectl api-resources --api-group=certificates.k8s.io -o name)
for resource in clustertrustbundles podcertificaterequests; do
    grep -Fxq "$resource.certificates.k8s.io" <<< "$certificate_apis" ||
        stop "Missing Kubernetes API: $resource"
done

release=$(helm --kubeconfig "$config" --kube-context "$context" \
    list -n kagent --filter '^kagent$' -o json)
if [[ $release == '[]' ]]; then
    OPENAI_API_KEY=bootstrap-placeholder \
        kagent --config "$runtime_dir/install.yaml" --timeout 10m install --provider OpenAI
else
    jq -e --arg chart "kagent-$expected_version" \
        'length == 1 and .[0].status == "deployed" and .[0].chart == $chart' \
        <<< "$release" >/dev/null || stop "Inspect the existing kagent release before running bootstrap"
    echo "Using the deployed kagent release."
fi

lab_kubectl -n kagent create secret generic openrouter \
    --from-file=OPENROUTER_API_KEY="$key_file" --dry-run=client -o json |
    lab_kubectl apply --server-side --field-manager=asf-runtime-bootstrap -f -

for manifest in openrouter python-sandbox payment-demo-sandbox code-runner; do
    lab_kubectl apply -f "$runtime_dir/$manifest.yaml"
done

for namespace in ate-system kagent; do
    lab_kubectl -n "$namespace" wait deployment --all --for=condition=Available \
        --timeout=300s --request-timeout=330s
done
lab_kubectl -n ate-system rollout status daemonset/atelet --timeout=300s --request-timeout=330s
lab_kubectl -n kagent wait --for=condition=Ready \
    sandboxtemplate/python sandboxtemplate/payment-demo agent/code-runner \
    --timeout=360s --request-timeout=390s
echo "kagent, Agent Substrate and code-runner are ready."
