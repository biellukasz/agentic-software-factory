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

for project in gitops/projects/bootstrap.yaml \
  gitops/projects/factory.yaml \
  gitops/projects/tekton-platform.yaml \
  gitops/projects/metrics-server.yaml \
  gitops/projects/factory-automation.yaml; do
  kubectl --kubeconfig "$kubeconfig" --context "$context" \
    apply -f "$project"
done

kubectl --kubeconfig "$kubeconfig" --context "$context" \
  apply -f gitops/bootstrap/root-application.yaml