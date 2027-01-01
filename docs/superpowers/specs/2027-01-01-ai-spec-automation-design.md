# AI spec automation on local kind — design

## Intent and why

Turn a GitHub Issue labelled `ai-spec` in `biellukasz/factory-payment-demo` into one
Draft PR that adds only `docs/specs/issue-<number>.md`. A human still reviews and merges
the spec; later a separate `ai-ready` flow will act on the approved spec.

The local kind cluster stays egress-only to GitHub (no inbound webhook endpoint). All
"factory as code": manifests live in this repository and Argo CD reconciles them. The
only non-Git state is the GitHub App Secret.

This design is modelled on [`piomin/ai-software-factory`](https://github.com/piomin/ai-software-factory).
We reuse its label-driven scan pattern: a small Kubernetes CronJob makes the decision
and creates a Tekton PipelineRun; all real work (agent interaction, validation,
publishing) runs as Tekton Tasks. We adapt that pattern to the local kind cluster
(egress-only GitHub access, existing kagent `spec-writer`, spec-only Draft PR). See the
Approaches section for the alternatives considered.

## Goals

- Poll open Issues in `factory-payment-demo` with label `ai-spec` every minute.
- Read the Issue title/body and the current `main` SHA at scan time, pass them to a
  PipelineRun.
- Run the existing spec-writer behaviour (kagent `spec-writer` definition, brainstorming
  skill, OpenRouter via agentgateway) on a workspace pinned to that `main` SHA.
- Produce one Markdown spec file at `docs/specs/issue-<number>.md` and open one Draft PR
  on branch `ai/spec-<number>` from `main`. The PR description shows unresolved decisions
  in an `Open questions` section.
- Avoid duplicates: no second run while one is active/succeeded, no second PR for the
  same Issue.
- Keep GitHub App credentials out of the agent step. Only components that talk to
  GitHub receive the App Secret.
- Every object except the Secret is declared in Git and synced by Argo CD.

## Non-goals / anti-goals

- No `ai-ready` flow, no code implementation, no auto-merge, no issue comments.
- No GitHub webhook / Tekton Triggers / public ingress. Outbound GitHub API only.
- No re-spec on Issue edits: once a PR exists for `ai/spec-<n>`, the Issue is skipped.
- No auto-deleting human-closed PR branches. Orphan branches are reported and require
  manual cleanup.
- No change to kagent installation (still bootstrapped by `scripts/bootstrap-runtime.sh`);
  only the spec-writer template CR is GitOps-managed here.

## Constraints

- Local kind on ARM64; egress to GitHub API allowed; `kagent` CLI v1.1.0 Linux
  arm64 release asset exists (`kagent-linux-arm64` + `.sha256`).
- Tekton Pipelines `v1.18.0` is installed via Argo CD in `tekton-pipelines`. Tekton
  Triggers `v0.37.5` has no cron CRD — hence the CronJob scheduler.
- Argo CD `factory-root` auto-syncs `gitops/applications/*.yaml`. AppProjects are
  applied by `scripts/bootstrap-gitops.sh`; `scripts/verify-gitops.sh` checks them.
- kagent Agent schema supports `spec.template.ref` (AgentTemplate) and
  `spec.workspace.repositories[0].ref` (branch/tag/full SHA). Agent preparation is
  asynchronous; a newly created Agent must become Ready before a session is created.
- Spec-writer's own prompt currently says to ask questions and stop for review; the
  automated prompt must forbid interactive questions and put unresolved decisions in
  `## Open questions`.
- `factory-payment-demo` has no `docs/` directory yet, no Issues; the test Issue will be
  created manually by the owner (our local `gh` has only READ on that repo).

## Approaches considered

1. **Tekton Triggers + GitHub webhook / CronTrigger** — webhook needs a public endpoint
   (rejected, local kind is egress-only); a Triggers cron type does not exist.
2. **CronJob scan → Tekton PipelineRun** (chosen; modelled on
   [`piomin/ai-software-factory`](https://github.com/piomin/ai-software-factory),
   `tekton/cronjob-requirements-scan.yaml`) — one-minute CronJob does only
   GitHub/Kubernetes lookups and creates a PipelineRun; the Tekton Pipeline does
   everything else. Works egress-only, simple RBAC, everything in Git.
3. **External cron on the host creating PipelineRuns** — rejected: work leaves the kind
   cluster and needs host-to-cluster API access.

Chosen runtime split: existing Tekton Pipelines; do not install Tekton Triggers.

## Decided parts

### Namespace and GitOps layout

- New namespace `factory-automation`.
- New AppProject `gitops/projects/factory-automation.yaml` (names `factory-automation`
  project) with destinations `factory-automation` and `kagent`, and whitelists for the
  kinds used below.
- New Application `gitops/applications/factory-automation.yaml` (created by
  `factory-root`) pointing at `infrastructure/automation` (Kustomize), with
  `automated: prune/selfHeal` and `RespectIgnoreDifferences`.
- New Application `gitops/applications/kagent-spec-writer.yaml` (created by
  `factory-root`) pointing at `infrastructure/kagent` with
  `directory.include: '{spec-writer-agenttemplate.yaml,spec-writer.yaml}'`,
  destination namespace `kagent`, `automated: prune/selfHeal`. Kagent manifests live
  with the rest of kagent configuration in `infrastructure/kagent/`.
- `scripts/bootstrap-gitops.sh` and `scripts/verify-gitops.sh` include the new AppProject.
- Objects under `infrastructure/automation/`: Kustomization, RBAC (ServiceAccounts,
  Roles/RoleBindings), ConfigMap with helper scripts (generated by Kustomize from
  `scripts/` files), CronJob, Tekton Pipeline + Tasks, README.
- `infrastructure/kagent/spec-writer-agenttemplate.yaml` defines AgentTemplate
  `spec-writer` in namespace `kagent`; `infrastructure/kagent/spec-writer.yaml`
  references it.
- Secret `github-app` in `factory-automation` is NOT in Git; a new
  `scripts/bootstrap-automation.sh` creates it from
  `~/.config/asf/github-app/{app-id,installation-id,private-key.pem}`.

### GitHub App

- Installed only on `biellukasz/factory-payment-demo`; permissions: Issues read,
  Contents read/write, Pull requests read/write (Metadata read-only implied).
- No webhook events subscribed (we never need inbound calls).
- Secret keys: `app-id`, `installation-id`, `private-key.pem`.
- Shared helper `gh-app-token.sh`: builds RS256 JWT with openssl and exchanges it for a
  1-hour installation token (`POST /app/installations/<id>/access_tokens`).

### CronJob `ai-spec-scan`

- Namespace `factory-automation`, schedule `* * * * *`, `concurrencyPolicy: Forbid`,
  `backoffLimit: 0`, `restartPolicy: Never`, `activeDeadlineSeconds: 120`, history
  limits 1/3. ServiceAccount `ai-spec-scanner`.
- Secret `github-app` mounted only here (and in the Publisher Task).
- Every minute:
  1. Mint installation token.
  2. Read `main` SHA via GitHub REST.
  3. List open Issues with label `ai-spec` (ignore pull requests).
  4. For each Issue number N:
     - Skip if any PR with head `ai/spec-N` exists (open, closed or merged).
     - Skip if branch `ai/spec-N` exists (log, manual cleanup).
     - PipelineRun name is fixed: `ai-spec-<N>`.
     - If a run exists: skip when running or succeeded; if failed/timed out/cancelled,
       delete and recreate while `factory-automation/retries` annotation < 3 (increment).
     - Create PipelineRun via the Kubernetes API (curl + SA token), handle HTTP 409
       with the same existing-run logic. No kubectl required.
  5. Params passed: `repo-full-name`, `base-branch` (`main`), `base-sha`, `issue-number`,
     `issue-title`, `issue-body` (the spec Task has no GitHub creds).
- RBAC for `ai-spec-scanner`: PipelineRun get/list/watch/create/delete in
  `factory-automation`; no other permissions.
- Image: pinned public Alpine (`alpine:3.22` or digest) with `apk add --no-cache bash
  curl jq openssl ca-certificates` in the step; ARM64 compatible.

### Pipeline `ai-spec`

Params: `repo-full-name`, `base-branch`, `base-sha`, `issue-number`, `issue-title`,
`issue-body`. One workspace `work` via volumeClaimTemplate (1Gi). Dedicated ServiceAccount
`ai-spec-runner` with least-privilege RBAC in namespace `kagent`: create/get/watch/delete
`agents.api.kagent.dev` (only needed by agent lifecycle); no Secret read permission.

Tasks:

1. **prepare-agent** — no GitHub creds. Create ephemeral Agent `ai-spec-<N>` in `kagent`
   from AgentTemplate `spec-writer`, with `spec.workspace.repositories: [{url:
   https://github.com/biellukasz/factory-payment-demo.git, ref: <base-sha>}]`. Poll until
   Agent condition Ready (timeout ~180s). Fail clearly if it never becomes Ready.
2. **draft** — no GitHub creds. Download pinned kagent CLI v1.1.0 for the node arch,
   verify `.sha256`; create a session for Agent `ai-spec-<N>`, invoke it with a task
   prompt containing Issue number/title/body and instructions: use the brainstorming
   skill internally, ask no human questions, return only the final Markdown spec; the
   spec must have sections for context/goals, scope, acceptance criteria, boundary
   cases, and `## Open questions` for every unresolved decision with options and a
   recommendation. Write the cleaned final Markdown to `/workspace/out/spec.md`
   (strip an outer markdown code fence if present) and keep the raw answer as an
   artifact for debugging.
3. **publish** (runAfter draft) — the only Pipeline Task mounting Secret `github-app`
   (as env vars), plus the workspace. Does not depend on any repo contents from the
   agent:
   - Validate the draft: exists, non-empty, valid text/markdown, bounded size, contains
     a top-level heading.
   - Mint a fresh installation token (agent run can outlive a token).
   - Validate: exactly the path `docs/specs/issue-<N>.md` will be added, branch
     `ai/spec-<N>` does not exist yet. Build the commit with the GitHub Git Data API
     from `base-sha` (+ base tree, one new blob, new tree, commit, new ref) and assert
     the resulting tree differs from the base tree by exactly that one added file (no
     modifications/deletions). No auto-merge.
   - Create the PR with `draft: true`, base `main`, head `ai/spec-<N>`, title
     `docs: spec for issue #<N>`; body links the Issue and includes the spec's
     `Open questions` section (or "None"). Commit/PR are attributed to the GitHub App
     bot via the installation token.
   - Idempotent: if the PR already exists, skip as success; if only the branch exists,
     fail with a clear message (manual cleanup).
4. **cleanup-agent** in `finally` (always runs) — delete ephemeral Agent `ai-spec-<N>`
   if present; best effort and logged. Sessions are not deleted.

### Image/tooling approach

Every step uses a pinned public Alpine image (ARM64) and installs the few tools it needs
with `apk add --no-cache` (bash, curl, jq, openssl, ca-certificates; kagent CLI from the
pinned GitHub release with checksum). No custom image registry is needed for the local
lab. Scripts live as files under `infrastructure/automation/scripts/` and are rendered
into a ConfigMap through Kustomize `configMapGenerator`; Task step scripts and CronJob
commands call them. Scripts should be unit-testable locally with stubbed `curl`/`kagent`.

### spec-writer template and prompt

- Create `AgentTemplate spec-writer` in namespace `kagent` (same model
  `openrouter-via-gateway`, pinned brainstorming skill commit `522986d…`, workspace
  supplied by each ephemeral Agent) with an unattended prompt: never ask a question or
  stop for review; unresolved decisions go to `## Open questions`.
- Update `infrastructure/kagent/spec-writer.yaml` to reference this template so the
  manual test Agent and the automation share one definition (keeps its pinned workspace
  SHA for manual runs).

## Acceptance criteria

- After Argo CD sync, the `factory-automation` Application is Synced/Healthy and contains
  CronJob, Pipeline, Tasks, AgentTemplate, RBAC and ConfigMap from Git.
- Adding label `ai-spec` to a PLN-limit Issue in `factory-payment-demo` starts one
  PipelineRun `ai-spec-<N>` on the next minute tick (within ~1 minute) and completes
  successfully in a few minutes.
- Exactly one Draft PR exists on branch `ai/spec-<N>`, base `main`, with the single diff
  file `docs/specs/issue-<N>.md`; the PR body shows an `Open questions` section for an
  ambiguous Issue.
- The spec was produced from the `main` SHA captured by the scanner (Agent workspace ref
  equals that SHA).
- Subsequent ticks do not create a second PipelineRun or PR for the same Issue; Issues
  without `ai-spec` and PRs are ignored.
- The draft/spec Task artifacts contain no GitHub App Secret values or App credentials;
  only the scanner CronJob and Publisher Task mount the Secret.
- Failure paths verified: no branch/PR on invalid draft; failed PipelineRun retried at
  most 3 times; `ai-spec-*` Agent cleaned up.

## What's left to the builder

- Exact Tekton YAML shape (inline `taskSpec` vs separate Tasks), kustomize file set,
  script decomposition, and whether Task pods get the SA token via automount (RBAC must
  stay minimal).
- Exact prompt wording for unattended brainstorming/spec output and extraction of
  `Open questions` for the PR body.
- Exact API calls for Git Data API tree validation and idempotency checks.
- Unit tests for scan selection/retry logic, token helper, draft validation, diff-path
  validation, PR body extraction; and a documented end-to-end verification procedure
  using one real Issue.
- Manual prerequisite: owner creates the GitHub App (permissions above), installs it on
  `factory-payment-demo`, downloads the private key, and provides App ID / Installation
  ID via `~/.config/asf/github-app/`; then runs `scripts/bootstrap-automation.sh`.
