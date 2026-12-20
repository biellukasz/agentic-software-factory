# Agentic Software Factory

[![License: Apache 2.0](https://img.shields.io/badge/License-Apache_2.0-blue.svg)](LICENSE)

**An open engineering lab exploring how to build, orchestrate,
secure, and verify AI-powered software delivery systems.**

This repository documents the incremental development of an
Agentic Software Factory using Kubernetes, cloud-native technologies,
deterministic workflows, and AI coding agents.

The project combines hands-on experiments, architectural decisions,
reproducible tutorials, and failure analysis.

## Motivation

AI coding agents are changing how software is written.

As code generation becomes faster, engineering teams face a different
set of challenges. Reviewing changes, verifying correctness, managing
permissions, controlling costs, and maintaining production reliability
all become increasingly important.

What happens when AI agents can generate software faster than humans
can confidently review it?

This project explores how software delivery platforms can address
that problem through automation, isolation, independent verification,
and human oversight.

## Research Question

> Can we build a software delivery platform that allows AI agents
> to implement changes independently while keeping security risks,
> verification costs, and human review workload under control?

We will explore this question through incremental implementation,
controlled experiments, measurable outcomes, and documented failures.

## Engineering Principles

### 1. Deterministic orchestration

Workflow execution, retry limits, and acceptance criteria are
controlled by deterministic software.

### 2. Isolated execution

AI agents operate in dedicated environments with explicitly defined
permissions, network access, and resource limits.

### 3. Independent verification

Agents implementing changes cannot modify the mechanisms responsible
for approving those changes.

### 4. Evidence-based review

Every automated verification step should produce structured evidence
that can be inspected by humans and other systems.

### 5. Bounded autonomy

Agent execution is constrained by retry limits, execution time,
resource budgets, and escalation policies.

### 6. Human accountability

Humans retain responsibility for approving changes and defining
the boundaries of automation.

### 7. Reproducibility

Each experiment should be reproducible using version-controlled
configuration, documented prerequisites, and explicit verification
steps.

## Target Architecture

The following diagram represents the intended architecture.
Individual components will be introduced and evaluated incrementally.

```mermaid
flowchart TD
    A["Task Specification"] --> B["Workflow Orchestrator"]
    B --> C["Isolated AI Builder"]
    C --> D["Deterministic Quality Gates"]

    D -->|Pass| E["Proof Artifacts"]
    D -->|Failure| F{"Retry Budget Available?"}

    F -->|Yes| C
    F -->|No| G["Human Escalation"]

    E --> H["Independent AI Reviewer"]
    H --> I["Pull Request"]
    I --> J["Human Approval"]
    J --> K["GitOps Deployment"]
    K --> L["Observability and Feedback"]
```

## Areas of Exploration

| Area | Focus |
| --- | --- |
| Agentic Software Engineering | AI-assisted software development |
| Harness Engineering | Agent environments, tools, and constraints |
| Platform Engineering | Reusable infrastructure and developer workflows |
| Cloud Native Security | Workload isolation and least privilege |
| Workflow Orchestration | Deterministic execution and bounded retries |
| Software Supply Chain Security | Artifact integrity and provenance |
| GitOps | Declarative infrastructure and application delivery |
| Observability | Runtime behavior, evidence, and operational feedback |
| Lean Engineering | Work-in-progress limits and failure escalation |

## Technology Landscape

The following technologies are candidates for the platform.
Their adoption will be evaluated through practical experiments.

| Component | Technologies |
| --- | --- |
| Local Kubernetes | kind, Docker |
| Networking | Cilium, eBPF |
| Network Observability | Hubble |
| Infrastructure Management | Helm, Kustomize |
| GitOps | Argo CD |
| Workflow Orchestration | Argo Workflows |
| AI Agent Platform | kagent |
| Verification Services | Go |
| Policy Enforcement | Kyverno, OPA |
| Artifact Integrity | Sigstore, Cosign |
| Monitoring | Prometheus, Grafana |
| Progressive Delivery | Argo Rollouts |

## v0.1.0 — Local Kubernetes Foundations

Install Docker, kind, kubectl, Helm and jq. Check the [CLI versions](versions.env)
and review the [environment guide](docs/environment.md) before sourcing the lab
in a fresh Bash or Zsh terminal.

```bash
source ./activate.sh && ./scripts/doctor.sh
```

The doctor checks local prerequisites without creating a cluster.
Install the Hubble CLI to run the [network lab](labs/01-network-policies/README.md).
After activation, run the following from the repository root.

```bash
./scripts/bootstrap.sh &&
  ./scripts/restore-lab.sh &&
  ./tests/network/test-isolation.sh
```

Read the [release notes](CHANGELOG.md) for verification results and limitations.
Follow the [cluster lifecycle guide](docs/bootstrap.md) to create the lab
with `./scripts/bootstrap.sh` or check it with `./scripts/verify.sh`.

## Repository Structure

One Git tag identifies the code, configuration and lab instructions for
each milestone. [ADR-0006](docs/adr/0006-monorepo-architecture.md) explains
why the project uses a monorepo and when to revisit that choice.

| Directory | Responsibility |
| --- | --- |
| `clusters/` | Local kind cluster configuration |
| `infrastructure/` | Platform components, starting with Cilium and Hubble |
| `scripts/` | Environment checks and cluster lifecycle |
| `labs/` | Exercises and mock workloads |
| `experiments/` | Failure injection and recovery procedures |
| `tests/` | Automated bootstrap and network checks |
| `docs/` | Architecture decisions and operating guides |
| `gitops/` | Desired state for each environment |
| `agents/` | Builder, reviewer and supervisor definitions |
| `workflows/` | Execution order, retries and escalation |
| `gates/` | Independent verification of proposed changes |
| `policies/` | Security and governance rules |
| `examples/` | Sample application for agent tasks |
| `tools/` | Supporting development tools |
| `website/` | Material for the release journal |

Directories containing only `.gitkeep` reserve space for planned work.

## Security Model

The [network lab](labs/01-network-policies/README.md) restricts outgoing
traffic from a mock builder. Hubble provides evidence when Cilium blocks
a request to the reviewer. The lab permits DNS queries to CoreDNS and
the kind nodes share a kernel. Keep untrusted workloads out of this lab.

Directory names confer no permissions. Before running agent submissions,
the platform will need restricted credentials, isolated execution and
independent checks from a trusted revision. A builder authorized to edit
the sample application must have its change rejected before tests run
if it also edits the gate that evaluates it.

## Repository Guide

| Directory | Contents |
| --- | --- |
| [scripts](docs/bootstrap.md) | Local preflight, bootstrap, verification and explicit teardown |
| [network lab](labs/01-network-policies/README.md) | Restore mock workloads and verify egress policies |
| [experiments](experiments/network/README.md) | Failure injection results and rollback |
| [clusters](clusters/README.md) | Four-node kind configuration, network settings, and verification commands |
| [docs/adr](docs/adr/README.md) | Architecture decisions, alternatives, and validation criteria |

## Roadmap

### Phase 1 — Secure Agent Sandbox Foundations

- [x] [Local multi-node Kubernetes cluster](clusters/README.md)
- [x] Network observability
- [x] Network isolation for mock workloads
- [x] Default-deny network policies
- [x] Automated network verification
- [x] Controlled failure injection

### Phase 2 — Platform Engineering and GitOps

- [x] [Monorepo architecture and component boundaries](docs/adr/0006-monorepo-architecture.md)
- [ ] Declarative infrastructure management
- [ ] GitOps reconciliation
- [ ] Service accounts and RBAC
- [ ] Secrets management
- [ ] Policy as Code

### Phase 3 — Deterministic Quality Gates

- [ ] Extensible verification services
- [ ] Contract and integration testing
- [ ] Structured proof artifacts
- [ ] Artifact integrity verification
- [ ] Independent gate execution

### Phase 4 — Agentic Engineering

- [ ] AI agent runtime
- [ ] Isolated builder environments
- [ ] Independent reviewer agents
- [ ] Tool access management
- [ ] Context isolation
- [ ] Resource and cost controls

### Phase 5 — Software Factory Orchestration

- [ ] Deterministic workflow templates
- [ ] Bounded retry mechanisms
- [ ] Automated pull request creation
- [ ] Human approval workflows
- [ ] Work-in-progress limits

### Phase 6 — Delivery and Evaluation

- [ ] Real-world application integration
- [ ] Progressive delivery
- [ ] Automated rollback
- [ ] Delivery performance measurement
- [ ] Human review workload analysis
- [ ] Cost and reliability evaluation

## Experimental Methodology

Each experiment follows a consistent structure.

1. Define the problem.
2. Establish a hypothesis.
3. Document architectural decisions.
4. Implement the smallest reproducible solution.
5. Verify expected behavior.
6. Introduce controlled failures.
7. Collect evidence.
8. Document findings and limitations.

Unexpected outcomes and failed experiments are part of the learning
process and will be documented alongside successful implementations.

## Engineering Journal

This repository accompanies an ongoing technical publication series.

**Building an Agentic Software Factory**

*From Kubernetes to Autonomous Software Delivery*

The series combines practical tutorials with engineering decisions,
implementation trade-offs, and lessons learned throughout the project.

Each major milestone will be associated with an identifiable Git
revision or release to support reproducibility.

## Project Status

**Early-stage engineering lab.**

The repository includes the architecture decisions, environment setup and the
[local cluster configuration](clusters/kind-config.yaml). Bootstrap installs Cilium
and Hubble before checking the four nodes and system workloads.

Initial experiments were conducted locally before the repository
was established. Their implementation will be introduced through
a structured sequence of commits.

The platform is experimental and is not intended for production use.

## License

Copyright © 2026 Łukasz Biel.

Unless otherwise indicated, the project's original software and technical
documentation are licensed under the [Apache License 2.0](LICENSE).
This includes infrastructure definitions, Kubernetes manifests, scripts,
agent definitions and verification tools. Łukasz Biel also grants this
license for his original software and technical documentation in `v0.1.0`.

### Publication content

Łukasz Biel reserves all rights to his original articles, drafts, LinkedIn
posts and editorial assets under `website/content/`. The Apache License
does not cover these materials. See the [publication terms](website/content/LICENSE.md)
for permissions and the exception for project code examples.

Third-party materials remain subject to their own licenses and terms.

## Author

**Łukasz Biel**

Exploring the intersection of AI, software architecture,
platform engineering, and cloud-native infrastructure.
[https://www.linkedin.com/in/%C5%82ukasz-biel-54856b93/](https://www.linkedin.com/in/%C5%82ukasz-biel-54856b93/)
