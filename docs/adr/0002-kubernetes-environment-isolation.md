# ADR-0002: Isolate Local Kubernetes Configuration

## Status

Accepted

## Date

2026-12-15

## Context

Developers working on the Agentic Software Factory may already
have access to multiple Kubernetes environments through their
default kubeconfig.

These environments may include shared development clusters,
staging environments, and production infrastructure.

During the initial setup, an existing Kubernetes context was
active on the development workstation.

Executing infrastructure commands without explicitly selecting
the intended environment could result in unintended changes
to unrelated clusters.

The project requires a predictable local development environment
that minimizes accidental cross-environment operations.

This decision was documented retrospectively after implementing
the initial environment isolation mechanisms.

## Decision Drivers

- Prevent accidental operations against unrelated clusters.
- Preserve existing developer Kubernetes configuration.
- Avoid dependencies on globally selected Kubernetes contexts.
- Support reproducible local development.
- Detect environment configuration errors before executing tests.
- Prevent Kubernetes credentials from entering version control.
- Establish a foundation for future workload identity isolation.

## Considered Options

### Option 1 — Shared kubeconfig

Use the default kubeconfig and switch between contexts manually.

Advantages:

- Minimal setup.
- Familiar Kubernetes workflow.
- Convenient context switching.

Disadvantages:

- Shared mutable configuration across terminal sessions.
- Increased risk of targeting an unintended cluster.
- Automation may depend on the current global context.

### Option 2 — Dedicated kubeconfig

Store a separate kubeconfig within the local project directory
and select it through the KUBECONFIG environment variable.

Advantages:

- Separation from existing Kubernetes configurations.
- Independent shell environments.
- Simple local activation.

Disadvantages:

- Developers must activate the environment.
- Missing or incorrectly configured environment variables
  can result in unintended configuration selection.

### Option 3 — Dedicated kubeconfig with Explicit Validation

Combine a project-specific kubeconfig with environment activation,
preflight checks, and explicit Kubernetes client configuration.

Advantages:

- Predictable configuration selection.
- Detection of missing or incorrect environment variables.
- Reduced dependency on global Kubernetes client state.
- Explicit cluster selection for automated operations.

Disadvantages:

- Additional validation logic.
- Maintenance of project-specific execution helpers.
- Protection depends on consistent use of the established tooling.

### Option 4 — Isolated Runtime and Dedicated Workload Identity

Execute automation in isolated environments using dedicated
identities and explicitly scoped permissions.

Advantages:

- Workload-specific authorization.
- Reduced exposure to developer credentials.
- Stronger separation of responsibilities.

Disadvantages:

- Additional infrastructure requirements.
- Increased identity and permission management complexity.

## Decision

We decided to use a dedicated project-local kubeconfig combined
with explicit environment validation for local development.

The local environment uses the following configuration.

| Setting | Value |
| --- | --- |
| Cluster name | `ai-factory` |
| Kubernetes context | `kind-ai-factory` |
| Kubeconfig | `kubeconfigs/local.yaml` |
| Activation script | `activate.sh` |

The project root is resolved dynamically to support different
repository locations.

Automated Kubernetes operations must explicitly select the
expected kubeconfig and Kubernetes context.

Verification scripts must validate the environment before
executing workload tests.

Unexpected environment configuration must terminate verification
with an infrastructure error.

Project-local Kubernetes credentials must be excluded from
version control.

Future in-cluster automation will use dedicated workload
identities and scoped Kubernetes permissions.

## Consequences

### Positive

- Existing Kubernetes configurations remain unchanged.
- Local development sessions can use independent configurations.
- Automation becomes less dependent on developer workstation state.
- Incorrect environment activation can be detected early.
- Contributors can clone the repository into different directories.

### Negative

- Developers must activate the local environment.
- Additional validation logic must be maintained.
- Local credentials require explicit lifecycle management.

### Risks and Limitations

Environment variables and shell scripts are operational guardrails.

They do not provide an authorization boundary against an
untrusted process with access to the developer filesystem.

Validating a kubeconfig path and context name does not independently
verify the identity of the Kubernetes API server.

The local kubeconfig must originate from a trusted source.

Future agent workloads must not receive developer kubeconfig files
or inherit unnecessary Kubernetes credentials.

## Validation

### Acceptance Criteria

- [x] A dedicated local kubeconfig exists.
- [x] Environment activation selects the intended kubeconfig.
- [x] The verification gate runs against the local cluster.
- [x] Repository relocation preserves environment activation.
- [x] Kubernetes credentials are excluded from Git.
- [ ] An unexpected kubeconfig path causes verification to stop.
- [ ] A missing KUBECONFIG variable causes verification to stop.
- [ ] An unexpected Kubernetes context causes verification to stop.

### Related Experiments

- FI-004 — Invalid Kubernetes Environment Configuration

## Related Decisions

- [ADR-0001: Use kind for Local Kubernetes Development](0001-local-kubernetes.md)

## References

- [Kubernetes kubeconfig documentation](https://kubernetes.io/docs/concepts/configuration/organize-cluster-access-kubeconfig/)
- [Kubernetes RBAC](https://kubernetes.io/docs/reference/access-authn-authz/rbac/)
- [Kubernetes Service Accounts](https://kubernetes.io/docs/concepts/security/service-accounts/)