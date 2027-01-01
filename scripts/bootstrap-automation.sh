#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
github_app_dir="${GITHUB_APP_DIR:-$HOME/.config/asf/github-app}"

for file in app-id installation-id private-key.pem; do
  if [[ ! -s "$github_app_dir/$file" ]]; then
    echo "Missing GitHub App file: $github_app_dir/$file" >&2
    exit 2
  fi
done

kubeconfig="$repo_root/kubeconfigs/local.yaml"
context="kind-ai-factory"

kubectl --kubeconfig "$kubeconfig" --context "$context" \
  --namespace factory-automation create secret generic github-app \
  --from-file=app-id="$github_app_dir/app-id" \
  --from-file=installation-id="$github_app_dir/installation-id" \
  --from-file=private-key.pem="$github_app_dir/private-key.pem" \
  --dry-run=client -o yaml |
  kubectl --kubeconfig "$kubeconfig" --context "$context" apply -f -
