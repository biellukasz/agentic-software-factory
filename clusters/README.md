# Local Kubernetes cluster

The [kind manifest](kind-config.yaml) defines one control plane and three workers
for experiments with scheduling, network isolation, and cross-node traffic.
The lab uses Docker Desktop on a single workstation.

**Bootstrap status** — This revision includes the topology. It leaves Cilium
installation to a separate step. On a fresh cluster, expect nodes to report
`NotReady` until a compatible network plugin initializes.

## Topology

| Node | Worker label | Intended use |
| --- | --- | --- |
| `ai-factory-control-plane` | — | Kubernetes API, scheduler, controllers, and etcd |
| `ai-factory-worker` | `workload=platform` | GitOps and observability |
| `ai-factory-worker2` | `workload=applications` | Applications and supporting services |
| `ai-factory-worker3` | `workload=factory` | Agent and verification experiments |

The labels describe where we intend to run workloads. Pods need scheduling
rules to select a worker. For example, a Pod with
`nodeSelector: {workload: factory}` requires the factory worker. If that
worker becomes unavailable, no other worker currently matches the selector.

All four nodes share the Docker host kernel and workstation resources.
The control plane has a single replica. Use this topology to study
cross-node communication. Running untrusted code requires additional
isolation, especially when a verifier must remain independent of a builder.

## Network settings

| Setting | Value | Purpose |
| --- | --- | --- |
| API server address | `127.0.0.1` | Bind the API to loopback on a dynamically assigned port |
| Pod subnet | `10.244.0.0/16` | Address range for Pods |
| Service subnet | `10.96.0.0/16` | Address range for cluster Services |
| `disableDefaultCNI` | `true` | Leave Pod networking to Cilium |

Check both subnets against local and VPN routes before provisioning.
If you change either range, review the Cilium IP allocation settings too.

## Verify an existing lab

The initial experiment used kind `v0.33.0` and Kubernetes `v1.37.0` on
macOS ARM64. The manifest leaves node image selection to the creation step.

Run these read-only checks from the repository root with the dedicated
lab kubeconfig in `kubeconfigs/local.yaml`. Keep that file out of Git.
If it is missing, stop and complete the lab setup first.

```bash
kubectl --kubeconfig "$PWD/kubeconfigs/local.yaml" --context kind-ai-factory \
  get nodes -L workload

kubectl --kubeconfig "$PWD/kubeconfigs/local.yaml" --context kind-ai-factory \
  get pods -n kube-system -o wide
```

1. Check that the four node names and three worker labels match the table.
2. After Cilium initializes, check that all four nodes report `Ready`.
3. Check that a Cilium agent runs on each node and that CoreDNS Pods are ready.

These checks establish cluster readiness. Cross-node connectivity and policy
enforcement require separate traffic tests.

## Architecture decisions

- [ADR-0001 — Local Kubernetes development](../docs/adr/0001-local-kubernetes.md)
- [ADR-0002 — Kubernetes environment isolation](../docs/adr/0002-kubernetes-environment-isolation.md)
- [ADR-0003 — Multi-node cluster topology](../docs/adr/0003-multi-node-cluster-topology.md)
