# Cilium and Hubble on kind

Cilium provides Pod networking and enforces the lab's network policies.
Hubble Relay collects flow observations across nodes. The CLI uses these
observations to check why a connection failed, and the UI helps investigate
individual flows. A timeout alone cannot establish that a policy blocked traffic.

The [kind manifest](../../clusters/kind-config.yaml) disables the default CNI.
On a fresh cluster, install Cilium after the API server responds and before
waiting for all nodes to become ready.

## What the lab overrides

| Helm value | Choice | Effect |
| --- | --- | --- |
| `ipam.mode` | `kubernetes` | Use the Pod ranges that Kubernetes assigns to nodes. |
| `kubeProxyReplacement` | `false` | Keep kube-proxy responsible for Service routing. |
| `routingMode` and `tunnelProtocol` | `tunnel` and `vxlan` | Carry Pod traffic between workers over the Docker network. |
| `operator.replicas` | `1` | Use one operator replica for this local lab. |
| `hubble.enabled` | `true` | Collect flow events on each node. |
| `hubble.relay.enabled` and `hubble.ui.enabled` | `true` | Enable cluster-wide queries and visual inspection. |

[values.yaml](values.yaml) contains only project overrides. The chart supplies
the other defaults. Review rendered changes whenever you update the chart
version, even if the overrides stay the same.

## Validate before installing

Start in the repository root in Bash or Zsh. Use the same terminal for
all steps. Stop if any command fails. The [environment guide](../../docs/environment.md)
covers prerequisites and troubleshooting.

```bash
source ./activate.sh && ./scripts/doctor.sh
```

Download the version pinned in [versions.env](../../versions.env) once.
Both checks below use the same archive. No Helm repository alias is required.

```bash
workdir="$(mktemp -d)"
values="$FACTORY_HOME/infrastructure/cilium/values.yaml"
chart="$workdir/cilium-$CILIUM_VERSION.tgz"

helm pull cilium --repo https://helm.cilium.io/ \
  --version "$CILIUM_VERSION" --destination "$workdir"

helm lint "$chart" --strict --kube-version "$KUBERNETES_VERSION" -f "$values"

helm template cilium "$chart" --namespace kube-system \
  --kube-version "$KUBERNETES_VERSION" -f "$values" > "$workdir/rendered.yaml"
```

Review the Cilium ConfigMap, the agent DaemonSet and the operator, Relay
and UI Deployments. Rendering checks the templates locally. It cannot
establish that the cluster accepts the resources or that traffic flows.
Keep the rendered file private because charts can generate credentials.

## Inspect the local release

Use the lab kubeconfig explicitly. The following commands require the
local kind API to be reachable. If a release exists, skip installation.

```bash
lab_config="$FACTORY_HOME/kubeconfigs/local.yaml"
lab_helm() {
  helm --kubeconfig "$lab_config" --kube-context kind-ai-factory \
    --namespace kube-system "$@"
}
lab_helm list --all --filter '^cilium$'
```

### First installation only

Run this command only after a successful listing confirms that the
release is absent and the cluster has no other CNI. A failed listing
is a reason to stop and check the lab configuration.

```bash
lab_helm install cilium "$chart" -f "$values" --wait --timeout 5m
```

### Verify an existing installation

```bash
lab_helm history cilium
lab_helm get values cilium -o yaml

kubectl --kubeconfig "$lab_config" --context kind-ai-factory \
  wait --for=condition=Ready nodes --all --timeout=120s

kubectl --kubeconfig "$lab_config" --context kind-ai-factory \
  -n kube-system get pods -o wide
```

Compare the latest deployed chart version with `CILIUM_VERSION` and the
release overrides with `values.yaml`. Ignore YAML key ordering and comments.
The stored overrides describe Helm's inputs. Manual changes to live resources
require separate inspection.

Expect four ready nodes, one ready Cilium agent per node, and ready operator,
CoreDNS, Relay and UI Pods. After a restart, inspect individual Pods before
relying on a controller's cached readiness counts.

## Inspect flows

In a dedicated terminal, activate the lab and start a loopback-only forward.

```bash
source ./activate.sh
kubectl --kubeconfig "$FACTORY_HOME/kubeconfigs/local.yaml" \
  --context kind-ai-factory -n kube-system port-forward svc/hubble-ui 12000:80
```

Open [Hubble UI](http://127.0.0.1:12000). Press Ctrl+C to stop the forward.
The Hubble CLI needs its own forward to `svc/hubble-relay` on `4245:80`.
See [ADR-0005](../../docs/adr/0005-cilium-and-hubble.md) for the network
verification contract and its limitations.
