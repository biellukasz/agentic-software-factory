#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$repo_root"

./scripts/doctor.sh

kubectl_lab=(kubectl --kubeconfig "$repo_root/kubeconfigs/local.yaml"
  --context kind-ai-factory --namespace argocd)

for deployment in argocd-server argocd-repo-server \
  argocd-redis argocd-applicationset-controller; do
  "${kubectl_lab[@]}" rollout status "deployment/$deployment" --timeout=90s
done

"${kubectl_lab[@]}" rollout status \
  statefulset/argocd-application-controller --timeout=90s

# kubectl diff also succeeds when a missing resource would be created only
# in dry-run output with a nonzero exit code. Check existence explicitly.
"${kubectl_lab[@]}" get appproject factory
"${kubectl_lab[@]}" diff -f gitops/projects/factory.yaml

printf 'Argo CD workloads are ready and the factory project matches Git configuration.\n'