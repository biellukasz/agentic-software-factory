# Argo CD on the local cluster

The laboratory uses the upstream Argo CD Helm chart. `versions.env` pins
the chart version and `infrastructure/argocd/values.yaml` contains the lab
overrides. The bootstrap downloads the chart into a temporary directory
and targets the dedicated `kind-ai-factory` context.

## Install and verify

Run from the repository root with Docker Desktop running.

```bash
source ./activate.sh
./scripts/bootstrap.sh
./scripts/bootstrap-gitops.sh
./scripts/verify-gitops.sh
```

`bootstrap.sh` provides Kubernetes and Cilium. `bootstrap-gitops.sh`
installs or upgrades Argo CD and applies the `factory` AppProject. The
AppProject allows applications to target the existing factory namespaces.
The GitOps bootstrap does not create an Application.

## Open the UI

```bash
kubectl --kubeconfig "$FACTORY_HOME/kubeconfigs/local.yaml" \
  --context kind-ai-factory --namespace argocd \
  port-forward --address 127.0.0.1 svc/argocd-server 8080:443
```

Open <https://127.0.0.1:8080>. Keep passwords and CLI tokens in local
credential storage. The chart declares `factory-reader` and its RBAC
rules. Set the account password separately on each fresh installation.