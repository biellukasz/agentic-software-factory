# ADR-0001: Use kind for Local Kubernetes Development

## Status

Accepted

## Date

2026-12-15

## Context

The Agentic Software Factory requires a Kubernetes environment
for developing and validating AI-assisted software delivery
workflows.

The initial development environment must support multi-node
experiments, custom networking components, workload isolation,
observability, and controlled infrastructure failures.

The project is intended to serve as a public engineering lab.
Contributors should be able to reproduce experiments without
access to corporate infrastructure or a paid cloud environment.

This decision was documented retrospectively following the
initial local Kubernetes experiments.

## Decision Drivers

- Local execution on developer workstations.
- Multi-node Kubernetes support.
- Custom Container Network Interface configuration.
- Compatibility with Cilium and Hubble.
- Declarative cluster configuration.
- Reproducible development environments.
- Suitability for automated integration tests.
- No mandatory cloud infrastructure costs.

## Considered Options

### Option 1 — kind

kind runs Kubernetes nodes as containers.

Advantages:

- Declarative cluster configuration.
- Explicit multi-node topology.
- Configurable Kubernetes node images.
- Support for disabling the default CNI.
- Documented integration with Cilium.
- Suitability for automated testing.

Disadvantages:

- Shared underlying host kernel.
- Limited representation of physical infrastructure failures.
- Additional environments required for cloud-specific integrations.

### Option 2 — k3d

k3d runs the K3s Kubernetes distribution inside Docker containers.

Advantages:

- Lightweight Kubernetes distribution.
- Multi-node cluster support.
- Local registry integration.
- Suitable for development and CI environments.

Disadvantages:

- Distribution-specific defaults.
- Additional configuration for custom networking.
- Potential differences from other Kubernetes distributions.

### Option 3 — Minikube

Minikube provides local Kubernetes clusters through multiple
execution drivers.

Advantages:

- Accessible local development experience.
- Multiple execution drivers.
- Built-in development tooling.
- Multi-node cluster support.

Disadvantages:

- Driver-specific behavior.
- Additional configuration for some multi-node scenarios.
- Greater variation between development environments.

### Option 4 — Managed Kubernetes

Managed Kubernetes services include GKE, EKS, and AKS.

Advantages:

- Managed control plane.
- Cloud infrastructure integrations.
- Native identity and storage services.
- Greater realism for production infrastructure experiments.

Disadvantages:

- Potential infrastructure costs.
- Cloud account and permission requirements.
- Provider-specific configuration.
- Increased onboarding complexity.
- Does not satisfy the local execution requirement.

## Decision

We decided to use kind as the initial Kubernetes environment
for the Agentic Software Factory.

The primary selection criteria were declarative configuration,
multi-node support, explicit control over CNI installation,
and suitability for reproducible infrastructure experiments.

The initial development environment uses Docker Desktop
on an ARM64 macOS workstation.

This decision applies to local development and integration testing.

The production Kubernetes distribution and hosting model remain
outside the scope of this decision.

## Consequences

### Positive

- Local experiments do not require paid cloud infrastructure.
- Cluster configuration can be maintained in version control.
- Networking components can be evaluated independently.
- Disposable clusters can support automated integration tests.

### Negative

- The environment depends on local container runtime availability.
- Workloads share workstation resources.
- Local networking behavior may differ from managed Kubernetes.
- Cloud-native integrations require separate validation.

### Risks and Limitations

Container-based Kubernetes nodes share an underlying kernel.

A multi-node kind cluster does not provide independent virtual
machine security boundaries.

Additional runtime isolation must be evaluated before executing
untrusted autonomous agent workloads.

Alternative Kubernetes platforms have not been benchmarked under
equivalent workload conditions.

## Validation

### Acceptance Criteria

- [x] A local Kubernetes cluster can be created.
- [x] Multiple worker nodes can be provisioned.
- [x] The default CNI can be disabled.
- [x] Cilium can be installed as the networking implementation.
- [x] Hubble Relay can connect to all four nodes.
- [x] Cross-node workload communication is available.
- [x] Network policies can restrict workload communication.
- [x] Automated verification can detect network policy regressions.
- [ ] A clean environment can be reproduced from the published
  repository instructions.

### Related Experiments

- FI-001 — Reviewer Unavailability
- FI-002 — Network Policy Regression

The initial validation was performed locally before the
corresponding implementation was published in this repository.

## Related Decisions

- [ADR-0002: Kubernetes Environment Isolation](0002-kubernetes-environment-isolation.md)
- [ADR-0003: Multi-Node Cluster Topology](0003-multi-node-cluster-topology.md)

## References

- [kind Documentation](https://kind.sigs.k8s.io/)
- [kind Configuration](https://kind.sigs.k8s.io/docs/user/configuration/)
- [Cilium on kind](https://docs.cilium.io/en/stable/installation/kind/)
- [k3d Documentation](https://k3d.io/stable/)
- [Cilium on K3s](https://docs.cilium.io/en/stable/installation/k3s/)
- [Minikube Multi-Node Clusters](https://minikube.sigs.k8s.io/docs/tutorials/multi_node/)
- [Google Kubernetes Engine Pricing](https://cloud.google.com/kubernetes-engine/pricing)
