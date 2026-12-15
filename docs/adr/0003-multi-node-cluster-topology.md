# ADR-0003: Adopt a Multi-Node Kubernetes Cluster Topology

## Status

Accepted

## Date

2026-12-15

## Context

The Agentic Software Factory requires a Kubernetes environment
that supports workload placement experiments, network isolation,
cross-node communication, and controlled infrastructure failures.

The platform is expected to contain several categories of workloads
with different responsibilities and operational characteristics.

These include platform infrastructure, application services,
AI agents, and independent verification components.

A single-node Kubernetes cluster would limit our ability to
investigate scheduling behavior and communication across nodes.

This decision was documented retrospectively after establishing
the initial local cluster topology.

## Decision Drivers

- Support cross-node networking experiments.
- Enable workload placement experiments.
- Establish logical workload categories.
- Support future scheduling and resource isolation policies.
- Enable controlled worker failure experiments.
- Maintain reasonable local resource consumption.
- Preserve reproducibility through declarative configuration.
- Prepare for future migration to managed node pools.

## Considered Options

### Option 1 — Single-Node Cluster

Run the Kubernetes control plane and all workloads on one node.

Advantages:

- Minimal infrastructure complexity.
- Lower local resource requirements.
- Simple provisioning and troubleshooting.

Disadvantages:

- No cross-node workload communication.
- Limited scheduling experiments.
- No independent worker failure simulation.
- Limited representation of distributed infrastructure.

### Option 2 — Multi-Node Cluster Without Workload Categories

Create one control-plane node and multiple interchangeable workers.

Advantages:

- Cross-node communication support.
- Distributed workload scheduling.
- Reduced configuration complexity.

Disadvantages:

- No explicit workload classification.
- Placement policies require additional configuration later.
- Infrastructure responsibilities are less visible.

### Option 3 — Multi-Node Cluster with Labeled Workers

Create one control-plane node and three workers with predefined
workload classification labels.

Advantages:

- Explicit infrastructure responsibilities.
- Support for node selectors and node affinity.
- Support for future dedicated workload scheduling.
- Reproducible cross-node experiments.
- A conceptual foundation for future node pool architecture.

Disadvantages:

- Additional local resource consumption.
- Additional scheduling configuration is required to enforce
  workload placement.
- One worker per category provides no redundancy within a category.

### Option 4 — Managed Kubernetes Node Pools

Use separate cloud-managed node pools for different workload classes.

Advantages:

- Independent infrastructure scaling.
- Workload-specific machine configurations.
- Access to cloud infrastructure capabilities.
- Greater realism for production reliability experiments.

Disadvantages:

- Additional infrastructure costs.
- Provider-specific configuration.
- Increased operational complexity.
- Does not satisfy the initial local development requirement.

## Decision

We decided to use a four-node kind cluster consisting of one
control-plane node and three labeled worker nodes.

The worker nodes represent three logical workload categories.

| Node | Label | Intended Responsibility |
| --- | --- | --- |
| Control Plane | N/A | Kubernetes cluster management |
| Worker 1 | `workload=platform` | Platform and infrastructure services |
| Worker 2 | `workload=applications` | Application workloads |
| Worker 3 | `workload=factory` | AI agents and verification workloads |

### Logical Architecture

```mermaid
flowchart TD
    CP["Kubernetes Control Plane"]

    CP --> P["Platform Worker"]
    CP --> A["Application Worker"]
    CP --> F["Factory Worker"]

    P --> P1["GitOps"]
    P --> P2["Observability"]

    A --> A1["Applications"]
    A --> A2["Application Services"]

    F --> F1["AI Builders"]
    F --> F2["AI Reviewers"]
    F --> F3["Verification Jobs"]
```

The diagram represents intended workload placement.
It does not describe the current scheduling guarantees.

### Reference Configuration

```yaml
nodes:
  - role: control-plane

  - role: worker
    labels:
      workload: platform

  - role: worker
    labels:
      workload: applications

  - role: worker
    labels:
      workload: factory
```

The initial implementation establishes workload classification
through node labels.

Scheduling enforcement through node selectors, affinity rules,
taints, and tolerations will be evaluated separately.

## Consequences

### Positive

- Network communication can be observed across worker nodes.
- Workload placement strategies can be evaluated independently.
- Worker availability experiments become possible.
- Infrastructure responsibilities are explicitly documented.
- Future scheduling policies can reference existing node labels.

### Negative

- Additional worker nodes consume local CPU and memory.
- A single worker per category limits redundancy.
- Strict placement requirements may leave workloads pending
  when their assigned worker becomes unavailable.
- The topology is more complex than a single-node environment.

### Risks and Limitations

Node labels describe infrastructure properties.

Labels alone do not enforce workload placement or prevent
other workloads from being scheduled on a node.

Scheduling constraints must not be treated as sufficient
security boundaries for untrusted workloads.

All kind nodes share the underlying container host kernel
and physical workstation resources.

The topology does not provide independent physical failure
domains or production-grade high availability.

The single control-plane node remains a single point of failure.

Dedicated execution environments for untrusted AI agents and
trusted verification services require separate evaluation.

## Validation

### Acceptance Criteria

- [x] A four-node Kubernetes cluster can be created.
- [x] All four nodes reach the Ready state.
- [x] The cluster contains one control-plane node and three workers.
- [ ] Each worker exposes its expected workload label.
- [x] Mock workloads can communicate across worker nodes.
- [x] Cross-node traffic can be observed through Hubble.
- [ ] Workload placement can be enforced using scheduling rules.
- [ ] Worker unavailability behavior has been evaluated.

The initial validation was performed in the local development
environment before the cluster implementation was published
in this repository.

### Verification Commands

```bash
kubectl --context kind-ai-factory get nodes -L workload
```

```bash
kubectl --context kind-ai-factory get pods -A -o wide
```

### Future Experiments

- Required node placement using node selectors.
- Preferred placement using node affinity.
- Dedicated worker scheduling using taints and tolerations.
- Worker draining and workload rescheduling.
- Workload behavior under resource pressure.

## Related Decisions

- [ADR-0001: Use kind for Local Kubernetes Development](0001-local-kubernetes.md)
- [ADR-0002: Isolate Local Kubernetes Configuration](0002-kubernetes-environment-isolation.md)

## References

- [kind Configuration](https://kind.sigs.k8s.io/docs/user/configuration/)
- [Kubernetes Scheduler](https://kubernetes.io/docs/concepts/scheduling-eviction/kube-scheduler/)
- [Assigning Pods to Nodes](https://kubernetes.io/docs/concepts/scheduling-eviction/assign-pod-node/)
- [Taints and Tolerations](https://kubernetes.io/docs/concepts/scheduling-eviction/taint-and-toleration/)
- [Topology Spread Constraints](https://kubernetes.io/docs/concepts/scheduling-eviction/topology-spread-constraints/)