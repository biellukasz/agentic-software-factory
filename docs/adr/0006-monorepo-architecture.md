# ADR-0006: Adopt a Monorepo Architecture

## Status

Accepted

## Date

2026-12-20

## Context

The Agentic Software Factory is an educational and experimental
platform for exploring AI-assisted software engineering,
Kubernetes-based agent execution, deterministic verification,
and GitOps-driven delivery.

The project is intended to provide a reproducible environment
that developers can clone, inspect, execute, and extend locally.

The platform will eventually consist of multiple components,
including infrastructure definitions, AI agents, workflow
orchestration, verification gates, security policies,
sample applications, and technical documentation.

The repository architecture must support both human contributors
and AI-assisted development workflows.

The project also serves as the foundation for a public technical
article series documenting the implementation and architectural
decisions behind the platform.

Each release should represent a reproducible milestone that
readers can explore independently.

## Decision Drivers

- Reproducibility of the complete laboratory environment.
- Low onboarding complexity.
- Availability of architectural context for AI agents.
- Atomic changes across related components.
- Consistent versioning of educational milestones.
- Maintainability by a single developer.
- Explicit ownership and trust boundaries.
- Future migration to multiple repositories if required.

## Considered Options

### Option 1 — Monorepo

Maintain all platform components, infrastructure definitions,
educational examples, documentation, and publication content
within a single Git repository.

Advantages:

- Simplified onboarding.
- Atomic cross-component changes.
- Unified release history.
- Easier discovery of architectural context.
- Consistent engineering conventions.
- Simplified reproduction of experiments.

Disadvantages:

- Limited repository-level permission isolation.
- Increased potential blast radius.
- Additional responsibility for enforcing component boundaries.
- Potential CI scalability challenges.
- Increased risk of excessive AI context consumption.

### Option 2 — Polyrepo

Maintain independent repositories for infrastructure, agents,
verification gates, workflows, GitOps configuration, and examples.

Advantages:

- Repository-level permission separation.
- Independent release cycles.
- Explicit team ownership.
- Reduced repository-level exposure for individual agents.

Disadvantages:

- Increased operational complexity.
- Cross-repository coordination.
- Dependency and version management overhead.
- More complex environment reproduction.
- Fragmented architectural context.

### Option 3 — Hybrid Architecture

Maintain related components in a shared repository while
separating security-sensitive components or deployment
configuration into dedicated repositories.

Advantages:

- Flexible ownership boundaries.
- Stronger separation of privileged components.
- Support for independent operational responsibilities.
- Reduced coordination overhead compared with a fully
  distributed repository model.

Disadvantages:

- Additional repository management.
- Cross-repository integration requirements.
- More complex release coordination.
- Increased onboarding complexity.

## Decision

Adopt a monorepo architecture with explicit logical
component boundaries.

The repository will contain the complete educational platform,
including its infrastructure, agents, workflows, verification
mechanisms, deployment configuration, sample applications,
and documentation.

Components will be organized according to their responsibilities
and expected trust boundaries.

## Repository Structure

```text
agentic-software-factory/
├── agents/
├── clusters/
├── docs/
├── examples/
├── experiments/
├── gates/
├── gitops/
├── infrastructure/
├── labs/
├── policies/
├── scripts/
├── tests/
├── tools/
├── website/
└── workflows/
```

## Component Responsibilities

| Directory | Responsibility |
| --- | --- |
| agents/ | Agent definitions and execution configuration |
| clusters/ | Kubernetes cluster definitions |
| docs/ | Architecture decisions and technical documentation |
| examples/ | Reference applications and demonstration workloads |
| experiments/ | Controlled failure injection and experiments |
| gates/ | Deterministic verification mechanisms |
| gitops/ | Declarative environment state |
| infrastructure/ | Platform infrastructure components |
| labs/ | Reproducible educational exercises |
| policies/ | Security and governance policies |
| scripts/ | Operational and bootstrap scripts |
| tests/ | Automated verification and integration tests |
| tools/ | Supporting engineering tools |
| website/ | Technical articles and publication content |
| workflows/ | Deterministic workflow orchestration |

## AI Context Management

The repository should support selective context retrieval
for AI-assisted development.

Future AI agents should receive only the information required
to complete their assigned task.

Context management may include:

- Repository-level engineering instructions.
- Component-specific instructions.
- Architecture Decision Records.
- Task-specific specifications.
- Dependency-aware context retrieval.
- Reusable agent skills.

Providing unrestricted repository context to every agent
may increase inference costs and introduce irrelevant
or conflicting instructions.

Agent instructions are guidance and must be complemented
by independently enforced technical controls.

## Security and Trust Boundaries

Logical directory separation alone provides no security
guarantees.

Future implementations must address the risk of AI agents
modifying the mechanisms responsible for evaluating their work.

The following controls are planned:

- Protected branches and mandatory reviews.
- Explicit code ownership.
- Restricted agent credentials.
- Scoped filesystem write permissions.
- Independent changed-path validation.
- Verification gates executed from trusted revisions.
- Separation of build and deployment permissions.
- Kubernetes RBAC and workload isolation.

Changes to privileged components require additional scrutiny.

Security-sensitive components include:

- Verification gates.
- Security policies.
- GitOps configuration.
- Infrastructure definitions.
- Workflow orchestration.
- CI/CD configuration.
- Test suites used as independent acceptance criteria.

These controls will be introduced incrementally and verified
through dedicated experiments.

## Release and Documentation Strategy

Git tags will identify reproducible laboratory milestones.

Each milestone should provide:

- Versioned infrastructure configuration.
- Relevant architectural decisions.
- Reproduction instructions.
- Verification procedures.
- Documented limitations.

The project will maintain one primary technical article
per release milestone, accompanied by a shorter LinkedIn post.

Articles may be written retrospectively and reference the
corresponding release tag without modifying historical releases.

## Consequences

### Positive

- Simplified project distribution and onboarding.
- Consistent release versioning.
- Improved discoverability of related components.
- Easier cross-component experimentation.
- Reduced repository management overhead.
- Support for public educational materials.

### Negative

- Additional controls are required to enforce trust boundaries.
- Repository-level permissions may be insufficient for
  security-sensitive production deployments.
- CI pipelines may require selective execution as the
  repository grows.
- AI context retrieval must be managed explicitly.
- Independent component releases may become more complex.

### Risks and Limitations

An agent could change both an application and the gate that checks it
in a single pull request. The planned path check must run from a trusted
base revision before any proposed code executes.

## Validation

### Acceptance Criteria

- [x] The root README lists each top-level component in this decision.
- [x] Git tracks every component directory, including empty placeholders.
- [x] The decision registry links to this record with the accepted date.

### Related Experiments

Once the builder exists, submit a change to the sample application
together with an edit to a trusted gate. Verify that the path check
rejects the request before the build starts. Repeat with only the
application change and confirm that the build can start.

## Reconsideration Criteria

This decision should be revisited if:

- Independent teams require repository-level ownership.
- Security requirements demand stronger access separation.
- Regulatory requirements introduce additional restrictions.
- Repository size significantly affects development workflows.
- Independent release cycles become necessary.
- The platform is adopted beyond its educational scope.

A hybrid architecture remains a potential future migration path.

Component boundaries should be maintained to minimize
the cost of future repository extraction.

## Related Decisions

- [ADR-0001 — Local Kubernetes](0001-local-kubernetes.md)
- [ADR-0002 — Kubernetes Environment Isolation](0002-kubernetes-environment-isolation.md)
- [ADR-0003 — Multi-Node Cluster Topology](0003-multi-node-cluster-topology.md)
- [ADR-0004 — Local Environment Bootstrap](0004-local-environment-bootstrap.md)
- [ADR-0005 — Cilium and Hubble](0005-cilium-and-hubble.md)
