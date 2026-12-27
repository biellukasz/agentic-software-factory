#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$repo_root"

./scripts/doctor.sh
source ./versions.env

kubeconfig="$repo_root/kubeconfigs/local.yaml"
context="kind-ai-factory"

chart_dir="$(mktemp -d)"
trap 'rm -rf -- "$chart_dir"' EXIT

helm pull argo-cd \
  --repo https://argoproj.github.io/argo-helm \
  --version "$ARGOCD_CHART_VERSION" \
  --destination "$chart_dir"

helm upgrade --install argocd "$chart_dir/argo-cd-$ARGOCD_CHART_VERSION.tgz" \
  --kubeconfig "$kubeconfig" \
  --kube-context "$context" \
  --namespace argocd \
  --create-namespace \
  --values infrastructure/argocd/values.yaml \
  --rollback-on-failure \
  --wait \
  --timeout 10m

kubectl --kubeconfig "$kubeconfig" --context "$context" \
  apply -f gitops/projects/factory.yaml