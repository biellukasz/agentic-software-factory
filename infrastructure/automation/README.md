# ai-spec automation

An `ai-spec` labelled Issue in `biellukasz/factory-payment-demo` is turned into one
Draft PR that adds only `docs/specs/issue-<number>.md`. The design is modelled on
[`piomin/ai-software-factory`](https://github.com/piomin/ai-software-factory); see
[`docs/superpowers/specs/2027-01-01-ai-spec-automation-design.md`](../../docs/superpowers/specs/2027-01-01-ai-spec-automation-design.md).

## How it works

- An `ai-spec-scan` CronJob (namespace `factory-automation`) runs every minute. It
  lists open Issues labelled `ai-spec`, checks for an existing PR/branch
  (`ai/spec-<n>`), and creates a fixed-name Tekton PipelineRun `ai-spec-<n>` via the
  Kubernetes API. It skips running/succeeded runs and retries failed runs at most 3
  times (`factory-automation/retries` annotation). No AI runs in the CronJob.
- The `ai-spec` Tekton Pipeline runs:
  1. `prepare-agent` — creates an ephemeral kagent Agent `ai-spec-<n>` from
     AgentTemplate `spec-writer` with its workspace pinned to the `main` SHA captured
     by the scanner.
  2. `draft` — invokes the Agent through the kagent CLI. The brainstorming skill runs
     internally; unresolved decisions go in `## Open questions`. The resulting
     Markdown is stored in `/workspace/out/spec.md`.
  3. `publish` — the only Task with the `github-app` Secret (env vars). It validates
     the draft, builds a commit containing only `docs/specs/issue-<n>.md` via the
     GitHub Git Data API, verifies the new tree differs from the base tree by exactly
     that one added file, creates branch `ai/spec-<n>` and a Draft PR whose body shows
     the `Open questions` section.
  4. `cleanup-agent` (Pipeline `finally`) — deletes the ephemeral Agent.

All runtime manifests are synced by Argo CD Application `factory-automation` (created by
`factory-root`) from `infrastructure/automation`. The kagent `AgentTemplate spec-writer`
and the manual `Agent spec-writer` live in `infrastructure/kagent/` and are synced by
Application `kagent-spec-writer`. The `github-app` Secret is the only object not stored
in Git.

## Prerequisites (manual, one-off)

1. Create a GitHub App (Settings → Developer settings → GitHub Apps) with repository
   permissions: **Issues: read**, **Contents: read and write**, **Pull requests: read
   and write** (Metadata read-only is implicit). Do not subscribe to webhook events.
2. Install the App only on `biellukasz/factory-payment-demo`.
3. Save the App ID, Installation ID and the generated private key:
   - `~/.config/asf/github-app/app-id`
   - `~/.config/asf/github-app/installation-id`
   - `~/.config/asf/github-app/private-key.pem`

   No newline issues: the private key file is mounted as the env var
   `GITHUB_APP_PRIVATE_KEY` directly.
4. Apply the AppProject (or run the full GitOps bootstrap) and wait for Argo CD to
   create the Application, Namespace and resources:

   ```bash
   kubectl --kubeconfig kubeconfigs/local.yaml --context kind-ai-factory \
     apply -f gitops/projects/factory-automation.yaml
   kubectl --kubeconfig kubeconfigs/local.yaml --context kind-ai-factory \
     -n argocd wait --for=jsonpath='{.status.sync.status}'=Synced application/factory-automation --timeout=180s
   ```

5. Create/update the Secret from the local key files (never commit it):

   ```bash
   ./scripts/bootstrap-automation.sh
   # or with a different directory:
   GITHUB_APP_DIR=/path/to/github-app ./scripts/bootstrap-automation.sh
   ```

## Verify

```bash
kubectl --kubeconfig kubeconfigs/local.yaml --context kind-ai-factory -n argocd get application factory-automation
kubectl --kubeconfig kubeconfigs/local.yaml --context kind-ai-factory -n factory-automation get cronjob,pipeline,serviceaccount
kubectl --kubeconfig kubeconfigs/local.yaml --context kind-ai-factory -n kagent get agenttemplate spec-writer
```

Create a test Issue in `biellukasz/factory-payment-demo` with label `ai-spec` and an
ambiguous requirement. Within a minute:

```bash
kubectl --kubeconfig kubeconfigs/local.yaml --context kind-ai-factory -n factory-automation get pipelinerun,pods
```

Expect one PipelineRun `ai-spec-<n>` that succeeds, one Draft PR on branch
`ai/spec-<n>` whose Files changed list is only `docs/specs/issue-<n>.md`, and an
`Open questions` section in the PR body. Subsequent ticks do not create duplicates.

## Limitations

- No `ai-ready` flow, no implementation, no auto-merge, no Issue comments.
- No webhook / inbound ingress; GitHub is polled once a minute.
- Editing an Issue after a run does not re-spec it once a PR/branch `ai/spec-<n>`
  exists. Orphan branches without a PR make the scanner skip the Issue and need manual
  cleanup; a failed run is retried at most 3 times.
- The PipelineRun uses a dedicated ServiceAccount (`ai-spec-runner`) allowed only to
  manage `agents.api.kagent.dev` in `kagent`; the `github-app` Secret is referenced
  only in the `publish` Task env.
