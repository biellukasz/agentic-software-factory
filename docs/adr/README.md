# Architecture Decision Records

This directory contains Architecture Decision Records (ADRs)
for the Agentic Software Factory project.

ADRs document significant architectural decisions, the context
in which they were made, the alternatives considered, and their
expected consequences.

They provide a historical record of how the platform evolves.

## Purpose

- Preserve architectural knowledge.
- Make engineering trade-offs explicit.
- Provide context for future contributors and AI agents.
- Support reproducible engineering experiments.
- Connect architectural decisions with implementation and verification.
- Reduce the risk of unintentionally violating established constraints.

## Decision Registry

Accepted, proposed, and historical decisions are listed below.

| ID | Decision | Status | Date |
| --- | --- | --- | --- |
| [ADR-0001](0001-local-kubernetes.md) | Use kind for Local Kubernetes Development | Accepted | 2026-12-15 |
| [ADR-0002](0002-kubernetes-environment-isolation.md) | Isolate Local Kubernetes Configuration | Accepted | 2026-12-15 |
| [ADR-0003](0003-multi-node-cluster-topology.md) | Adopt a Multi-Node Kubernetes Cluster Topology | Accepted | 2026-12-15 |
| [ADR-0004](0004-local-environment-bootstrap.md) | Use Shell Scripts for Local Environment Bootstrap | Accepted | 2026-12-16 |
| [ADR-0005](0005-cilium-and-hubble.md) | Use Cilium and Hubble for Network Isolation and Verification | Accepted | 2026-12-16 |
| [ADR-0006](0006-monorepo-architecture.md) | Adopt a Monorepo Architecture | Accepted | 2026-12-20 |

## When to Write an ADR

An ADR should be created when a decision significantly affects
one or more of the following areas:

- System architecture and component boundaries
- Infrastructure and deployment models
- Security and trust boundaries
- Technology selection
- Agent permissions and execution environments
- Verification and quality gates
- Operational reliability
- Software supply chain integrity
- Long-term maintainability

Routine implementation details and minor configuration changes
generally do not require an ADR.

## Decision Lifecycle

```mermaid
stateDiagram-v2
    [*] --> Proposed
    Proposed --> Accepted
    Proposed --> Rejected
    Accepted --> Deprecated
    Accepted --> Superseded
    Deprecated --> Superseded
```

| Status | Description |
| --- | --- |
| Proposed | The decision is under consideration. |
| Accepted | The decision is approved and currently applicable. |
| Rejected | The proposal was evaluated and rejected. |
| Deprecated | The decision is no longer recommended. |
| Superseded | A newer ADR replaces the decision. |

## Naming Convention

Each ADR uses a sequential four-digit identifier and a descriptive
filename written in lowercase kebab-case.

```text
NNNN-short-descriptive-title.md
```

The identifier `0000` is reserved for the ADR template.

Identifiers must remain stable and must not be reused.

## Creating a New ADR

1. Identify the architectural problem.
2. Review existing decisions.
3. Copy the [ADR template](0000-template.md).
4. Assign the next available identifier.
5. Describe the context and decision drivers.
6. Evaluate relevant alternatives.
7. Document the decision and its consequences.
8. Define the validation strategy.
9. Add the decision to the registry.
10. Submit the decision for review.

## Updating Existing Decisions

Accepted ADRs preserve the original architectural reasoning.

When a decision changes significantly:

1. Create a new ADR.
2. Reference the previous decision.
3. Update the previous ADR status to `Superseded`.
4. Link both decisions.
5. Update the decision registry.

Minor corrections, additional references, and validation results
may be added without replacing the original decision.

## Validation and Evidence

Whenever practical, architectural decisions should include measurable
acceptance criteria and a verification strategy.

Supporting evidence may include:

- Automated tests
- Infrastructure manifests
- Controlled failure experiments
- Network flow observations
- Performance measurements
- Structured proof artifacts

Validation results should distinguish verified behavior from
assumptions and future work.

## AI-Assisted Engineering

ADRs form part of the architectural context available to AI agents
working on this project.

Agents should consult relevant accepted decisions before proposing
architectural changes.

Changes that conflict with an accepted decision require explicit
architectural review.

Security-critical constraints should also be enforced through
independent technical controls and deterministic verification gates.

## Retrospective Decisions

Some initial experiments were conducted before this repository
was established.

Decisions documented retrospectively must be identified as such.
Their documentation should distinguish original motivations from
observations made after implementation.

## References

- [Architecture Decision Records](https://adr.github.io/)
- [Markdown Any Decision Records](https://adr.github.io/madr/)
- [Documenting Architecture Decisions by Michael Nygard](https://cognitect.com/blog/2011/11/15/documenting-architecture-decisions)
