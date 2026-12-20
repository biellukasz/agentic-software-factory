# Local cluster lifecycle

Use a dedicated checkout and the local Docker engine. Read the
[environment guide](environment.md) first. The default name is
`ai-factory`. Only one cluster with this name can exist per engine.
Use a trusted checkout and keep its ignored kubeconfig private.

## Create or resume setup

From the repository root in Bash or Zsh, run the following commands together.

```bash
source ./activate.sh && ./scripts/bootstrap.sh
```

The script runs the doctor, asks kind for local clusters, and follows
the [four-node topology](../clusters/README.md). A fresh installation needs
access to the kind node image, the official Cilium Helm repository and
the registries used by the chart. Version pins come from [versions.env](../versions.env).

| Local state | Action |
| --- | --- |
| No cluster and no lab kubeconfig | Create the named cluster and write only the lab kubeconfig. |
| Existing cluster and matching credentials | Reuse the cluster. Start stopped nodes separately before running bootstrap. |
| Stale file, missing credentials or mismatched cluster | Stop for inspection. No automatic deletion or credential replacement. |
| API ready and no Cilium release | Install the pinned [Cilium chart](../infrastructure/cilium/README.md) with the repository overrides. |
| Deployed release at the pinned version | Preserve its revision and run verification. |
| Other release state or version | Stop. Inspect Helm history and plan recovery or an explicit upgrade. |

Use this workflow only with the supplied kind topology and no competing CNI.
The first install pulls the pinned Cilium archive with a temporary Helm cache.
It does not depend on a pre-existing repository index. The chart installation
has a ten-minute timeout. The API server starts before Pod networking. Waiting for all nodes to become
ready before installing Cilium would block first creation. Failed setup retains
resources for diagnosis. Run one lifecycle operation at a time.

Bootstrap does not reconcile edited Helm values on an existing release.
Review changes separately before applying an upgrade.

Bootstrap only prepares the platform. Run the separate
[lab restore and gate](../labs/01-network-policies/README.md) for the mock workloads.

## Verify without provisioning

```bash
source ./activate.sh && ./scripts/verify.sh
```

The check compares the lab configuration with the configuration returned
by kind, including credentials. Avoid shell tracing during these checks.
It verifies the Helm release, four ready nodes, their kubelet versions and
worker labels, and the rollouts of Cilium, Envoy, the operator, CoreDNS,
Relay and UI. The final check lists both Hubble Services.

Exit zero means the infrastructure checks passed. Treat every nonzero
exit as a stop. A successful check does not exercise workload traffic
or verify policy enforcement.

## Diagnose a stopped or incomplete cluster

Check the Docker engine and container state first.

```bash
docker --context "$DOCKER_CONTEXT" ps -a --filter 'label=io.x-k8s.kind.cluster=ai-factory'
```

If only the network installation failed, inspect the release with the
[Helm diagnostics](../infrastructure/cilium/README.md). A retry can install
an absent release. A failed release needs operator review. If the
kubeconfig is stale, inspect the selected Docker context and cluster
name before recovering credentials. Never substitute a work kubeconfig.

## Delete the local lab

**This destroys the cluster and its local workload data.** Back up anything
you need first. The command requires the exact name and matching lab
credentials. It is separate from bootstrap and verification.

```bash
source ./activate.sh && ./scripts/teardown.sh --confirm ai-factory
```

After deletion the script removes the empty local kubeconfig. Repeating
the command with both the cluster and file absent succeeds. To keep your
workloads, leave the cluster in place.

## Exercise the safety checks

Run `./tests/bootstrap/guards.sh` without a cluster. It uses stub commands
to check that invalid arguments and incorrect configuration paths stop
before Docker, kind, Helm or kubectl can run.
