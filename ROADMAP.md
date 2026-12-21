# Building an Agentic Software Factory on Kubernetes

**From Enterprise Agent Platform to Verified Software Delivery**

The project asks whether agents can reduce the time engineers spend reviewing
changes without increasing regressions or the cost of delivery. The first
end-to-end exercise will add one connector to a synthetic payment service.

## Resume here — ASF-019

**v0.2.0 is in progress.** [v0.1.0](CHANGELOG.md) is released. ASF-017
established the [monorepo](docs/adr/0006-monorepo-architecture.md).
ASF-018 added GitHub rules and [CODEOWNERS](.github/CODEOWNERS) in
[PR #1](https://github.com/biellukasz/agentic-software-factory/pull/1).
The current solo workflow requires a PR with zero approvals. This does
not enforce independent review. Tag protection and required CI remain open.

The next exercise is manual. No cluster health check has been recorded
for this step yet. Start from the repository root in a fresh terminal.
Check for unfinished work before switching branches. Stop on any error.

1. Inspect `git status -sb`. After saving local work, run `git switch main`
   and `git pull --ff-only origin main`. Confirm that `.github/CODEOWNERS`
   assigns the default owner. Keep unpublished article drafts local.
2. Run `source ./activate.sh`, then `./scripts/doctor.sh`. Confirm the
   dedicated kubeconfig, Docker context `desktop-linux` and Kubernetes
   context `kind-ai-factory` against the [environment guide](docs/environment.md).
3. Run `./scripts/verify.sh` and record the status of all four nodes,
   Cilium and Hubble. If a check fails, diagnose it before installing anything.
4. Inventory namespaces, Deployments, mock Pods, Services, NetworkPolicies
   and Helm releases. Record the current owner and proposed GitOps owner
   for each lab resource. Check the [builder lifetime](labs/01-network-policies/README.md)
   before interpreting a failed probe.
5. Draw the bootstrap boundary and decide which script stops managing
   each resource after handover. Keep failure injection manifests outside
   the reconciliation path.

## Two layers

**Agent platform.** Kubernetes, networking, GitOps, agent execution,
credentials, model access and telemetry. The platform supplies a workspace
at a known revision and controls which tools each role can reach.

**Software factory.** A workflow accepts a specification, delegates a bounded
change, verifies the patch independently and gives a human the evidence
needed to decide whether to merge. The workflow owns the counters and
state transitions. A model cannot waive a failed check.

The [ADR registry](docs/adr/README.md) records accepted decisions.
Technology choices below are candidates until the corresponding experiments
and decision records are complete.

## Release plan

| Release | Milestone | Evidence needed to finish |
| --- | --- | --- |
| v0.1.0 | Kubernetes foundations — released | Four-node kind lab, Cilium and Hubble, positive and negative network tests and failure experiments. |
| v0.2.0 | GitOps foundation | Reconcile the lab from Git, demonstrate drift detection and recovery, and rerun the network gate. |
| v0.3.0 | Agent runtime | Evaluate kagent with Agent Substrate first. Record the seven runtime experiments below on ARM64. |
| v0.4.0 | Agent connectivity | Route model and MCP calls through agentgateway. Demonstrate an allowed call and a denied call for each role without exposing provider keys. |
| v0.5.0 | Agent observability | Trace one task through OpenTelemetry and Phoenix. Check redaction and record latency, token usage and cost when available. |
| v0.6.0 | Factory orchestration | Run a deterministic blueprint with a mock builder, test retry exhaustion and compare Argo Workflows with ADK graphs for reviewer coordination. |
| v0.7.0 | Reference application | Build a Java and Spring Boot payment service with synthetic fixtures, a mock provider and independently maintained contract tests. |
| v0.8.0 | Autonomous builder | Turn an issue into a candidate patch within one connector. Reject edits outside its scope before executing candidate code. |
| v0.9.0 | Independent verification | Run trusted gates in a fresh environment, generate proof artifacts and obtain a context-isolated review. Inject a regression and a missing prerequisite. |
| v1.0.0 | End-to-end factory | Demonstrate issue → implementation → gates → review → PR → human approval → GitOps deployment. Verify that the builder cannot merge or deploy. |
| v1.1.0 | Factory optimization | Replay comparable tasks, measure review time and cost per accepted PR, and evaluate retry and WIP limits. |
| v1.2.0 | Progressive delivery | Trigger an anomaly in a test deployment and verify that Argo Rollouts stops or rolls back the release. |

After the reference workflow is reliable, evaluate CiteScope as a separate
real-world integration. Keep the public lab runnable without access to it.

## v0.2.0 — GitOps sequence

| Step | Exercise |
| --- | --- |
| ASF-019 | Synchronize main, inventory the lab and define bootstrap ownership. |
| ASF-020 | Compare Argo CD and Flux against learning goals, recovery and local resource limits. |
| ASF-021 | Record the choice and ownership boundary in ADR-0007. |
| ASF-022 | Install the selected controller separately from the v0.1.0 cluster bootstrap. |
| ASF-023 | Scope source repositories, destinations and RBAC. For Argo CD, use an AppProject. |
| ASF-024 | Bootstrap from GitHub. Test a root Application, child health checks and sync waves with Kustomize if Argo CD is selected. |
| ASF-025 | Transfer lab ownership in order. Apply namespaces and policies before mock workloads. Avoid two active writers. |
| ASF-026 | Change a replica count and observe detection, then enable and verify self-healing. |
| ASF-027 | Inject a controlled failure, recover through Git and verify isolation with Hubble. |
| ASF-028 | Record evidence and limitations, then tag v0.2.0. |

Argo CD is the leading candidate. Keep Docker, kind and Cilium in the local
bootstrap. A separate GitOps bootstrap installs the controller and its
initial Git reference. Verify that an unhealthy dependency actually blocks
the next wave. Keep the standalone network lab available on clusters where
GitOps has not taken ownership.

## v0.3.0 — Runtime experiments

Use the existing local lab. Record pinned versions, resource usage and
compatibility with Cilium. Start with synthetic tasks and a mock model
where possible. Require explicit budget approval before paid model calls.

| ID | Pass condition |
| --- | --- |
| RT-001 | Required components become ready on kind ARM64 within the measured Docker resource budget. |
| RT-002 | A Codex or Claude harness completes a bounded task and reports completion. |
| RT-003 | The workspace matches the requested full Git SHA, including after the branch advances. |
| RT-004 | Allowed connections work and denied traffic has attributable evidence at the enforcing layer. |
| RT-005 | Builder and reviewer share neither session history nor write credentials. |
| RT-006 | A patch can be exported and independently applied to the recorded base revision. |
| RT-007 | A timeout or crash stops the task, releases resources and leaves a diagnostic record. |

If a required capability fails, compare a Kubernetes Job and coding CLI
on the same task before committing to a runtime. Record any isolation gaps.

## Controls before autonomous operation

- Start with one task and a time and cost budget. Cap work awaiting human
  review at two open factory PRs. Reserve capacity before starting work.
- Allow an initial implementation and at most two repair attempts. Escalate
  as `needs-human-attention` when exhausted. Track infrastructure failures
  separately. Missing evidence stops the run and never counts as success.
- Evaluate changed paths using a trusted base revision. Keep protected
  checks and acceptance tests outside the builder's writable workspace.
- Give the reviewer the specification, diff, relevant rules and test
  evidence in a fresh session. Give only a trusted publisher permission
  to open PRs. Require human approval before deployment.
- Attach the base and candidate revisions, input and expected output,
  observed result, checks, attempts and reviewer findings to each PR.
  Redact credentials and sensitive payloads before storing traces or reports.
- Capture review time, regressions, intervention rate and total cost from
  the first trial. Count failed attempts in cost per accepted PR.

## Platform references and optional components

The [Agent Platform Course](https://github.com/dimetron/agent-platform-course)
and its [platform guide](https://github.com/dimetron/agent-platform-course/blob/main/course/platform/README.md)
are references for dependency ordering, version locks, virtual keys,
declarative agents, health checks and component-specific skills. Verify
the manifests and versions against this cluster before adoption.

Keep GitHub as the initial source of truth. Evaluate Gitea for isolated
workspaces, Keycloak for SSO, CloudNativePG and RustFS for persistent state
as requirements emerge. Check runtime storage prerequisites before installation.
Defer Istio, Tailscale and additional trace backends until an experiment needs them.

| Engineering reference | Design to test |
| --- | --- |
| [Stripe Minions](https://stripe.dev/blog/minions-stripes-one-shot-end-to-end-coding-agents-part-2) and [Payment Method Factory](https://stripe.dev/blog/stripes-payment-method-factory-orchestrating-agents-for-repeated-custom-integrations) | Small tasks, deterministic coordination and reviewed skill improvements. Compare one repair with our two-repair limit. |
| [Uber SWE Benchmark](https://www.uber.com/us/en/blog/uber-swe-benchmark/) and [uReview](https://www.uber.com/us/en/blog/ureview/) | Hidden acceptance tests and filtering low-value review comments. |
| [Ramp Integration Factory](https://engineering.ramp.com/post/integrations-that-write-themselves) | One connector per change and redacted request/response evidence. |
| [Shopify Helix](https://shopify.engineering/helix) | Small checkpoints and context-isolated reviewers. |

After the factory is complete, write one retrospective tutorial and a
short LinkedIn post per release tag. Keep the original tags intact.
