# AI Spec Automation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Turn an `ai-spec` labelled Issue in `biellukasz/factory-payment-demo` into one Draft PR adding only `docs/specs/issue-<n>.md`, fully managed from Git via Argo CD and Tekton on local kind.

**Architecture:** A one-minute `ai-spec-scan` CronJob (modelled on `piomin/ai-software-factory`) reads GitHub Issues and creates a fixed-name Tekton PipelineRun `ai-spec-<n>` via the Kubernetes API. Pipeline `ai-spec` runs `prepare-agent` (ephemeral kagent Agent from AgentTemplate `spec-writer`, workspace pinned to the captured `main` SHA), `draft` (kagent CLI session + brainstorming spec), `publish` (only task with GitHub App Secret; Git Data API single-file commit + Draft PR) and a `finally` cleanup Task.

**Tech Stack:** Bash + Alpine steps, Tekton Pipelines v1.18.0, kagent v1.1.0 CLI, Kubernetes CronJob/API, GitHub App installation tokens + GitHub REST/Git Data API, Argo CD, Kustomize, shell unit tests with stubbed `curl`.

**Spec:** `docs/superpowers/specs/2027-01-01-ai-spec-automation-design.md`

## Global Constraints

- Destination repo: `biellukasz/factory-payment-demo`, base branch `main`, branch `ai/spec-<n>`, file `docs/specs/issue-<n>.md`.
- Label: `ai-spec`; CronJob schedule `* * * * *`, `concurrencyPolicy: Forbid`, fixed PipelineRun name `ai-spec-<n>`, max 3 retries, annotation `factory-automation/retries`.
- GitHub App permissions: Issues read, Contents read/write, Pull requests read/write; no webhooks.
- Secret name `github-app` (keys `app-id`, `installation-id`, `private-key.pem`) in namespace `factory-automation`; never in Git; mounted only in scanner CronJob and Publisher Task.
- Everything except the Secret is in Git and reconciled by Argo CD (`factory-automation` AppProject + Application created by `factory-root`).
- Do NOT `git push` without explicit user consent (AGENTS.md). Ask before manual vs automatic changes.
- Pin base image `alpine:3.22`; kagent CLI `1.1.0` with `.sha256` verification; brainstorming skill commit `522986dabe61efd8bee711a6ffe30df679cf6195`.

## Review Focus

- Issue title/body with quotes, newlines, `$(...)`, backticks or shell metacharacters must never execute or corrupt JSON/params (scanner → PipelineRun JSON; Task prompt file quoting).
- Empty/null or oversized Issue body; agent returning an empty answer or a single outer Markdown code fence (must strip fence, reject empty, never publish garbage).
- GitHub API 5xx/transient failures or a base tree that already contains `docs/specs/issue-<n>.md` (no partial branch/PR; reject modification).
- Existing branch `ai/spec-<n>` without PR, or PR in any state (skip, never duplicate; branch-without-PR fails clearly).
- Agent never becomes Ready or invocation fails/times out: pipeline fails without PR, `finally` cleanup deletes the ephemeral Agent, retry bounded to 3.

---

### Task 1: Script scaffolding, token helper and test harness

**Files:**
- Create: `infrastructure/automation/scripts/gh-app-token.sh`
- Create: `tests/automation/lib.sh`, `tests/automation/test-gh-app-token.sh`
- Create: `tests/automation/run.sh`

**Interfaces:**
- Produces: `gh-app-token.sh` reads `GITHUB_APP_ID`, `GITHUB_APP_INSTALLATION_ID`, `GITHUB_APP_PRIVATE_KEY`, optional `GITHUB_API_URL` (default `https://api.github.com`) and prints one installation token to stdout.
- Produces: `tests/automation/lib.sh` helpers `fail <msg>`, `assert_eq <expected> <actual> <msg>`, `assert_contains <haystack> <needle> <msg>`, `new_tmpdir` (sets `$TMPDIR_TEST`), `write_stub <name>` (executable stub in `$TMPDIR_TEST/bin`).

- [ ] Write failing test `test-gh-app-token.sh`:
  - Generate real RSA key with `openssl genrsa` in temp dir; export it as `GITHUB_APP_PRIVATE_KEY`.
  - Stub `curl` to dump its argv and stdin, verify the URL ends `/app/installations/4242/access_tokens`, method `POST`, Authorization starts `Bearer `, and print `{"token":"ghs_test"}`.
  - Assert stdout equals `ghs_test`.
  - Decode JWT header/payload; assert `alg=RS256`, `iss=1234`, `iat` ≈ now-60, `exp` ≈ now+540; verify signature using openssl public key derived from test key.
  - Assert missing env exits non-zero before calling curl.
- [ ] Write `run.sh` that runs every `tests/automation/test-*.sh` with `set -euo pipefail` and prints `[PASS] <name>`; run `bash tests/automation/run.sh` → fails (script missing).
- [ ] Implement `gh-app-token.sh` (bash, openssl base64url helper, `openssl dgst -sha256 -sign` on the private key via temp file or process substitution, `curl -fsS -X POST`, `jq -er .token`).
- [ ] Run `bash tests/automation/run.sh` → PASS.
- [ ] Commit: `git add infrastructure/automation/scripts/gh-app-token.sh tests/automation && git commit -m "feat(automation): add GitHub App installation token helper"`.

---

### Task 2: `prepare-agent` and `cleanup-agent` scripts

**Files:**
- Create: `infrastructure/automation/scripts/prepare-agent.sh`, `infrastructure/automation/scripts/cleanup-agent.sh`
- Test: `tests/automation/test-agent-lifecycle.sh`

**Interfaces:**
- `prepare-agent.sh` env: `AGENT_NAME`, `REPO_URL`, `BASE_SHA`, `KAGENT_NAMESPACE` (default `kagent`), `AGENT_TEMPLATE` (default `spec-writer`), `KUBE_API` (default `https://kubernetes.default.svc`), `SA_TOKEN_PATH`, `SA_CA_PATH`, `READY_TIMEOUT_SECONDS` (default `180`), `POLL_SECONDS` (default `5`).
- `cleanup-agent.sh` env: `AGENT_NAME`, `KAGENT_NAMESPACE`, `KUBE_API`, `SA_TOKEN_PATH`, `SA_CA_PATH`; always exits 0 after logging (best effort).
- Both use `curl --cacert "$SA_CA_PATH" -H "Authorization: Bearer $(cat "$SA_TOKEN_PATH")"` against `/apis/api.kagent.dev/v1alpha3/namespaces/<ns>/agents`.

- [ ] Tests in `test-agent-lifecycle.sh` (stub `curl`):
  - `creates Agent from template with pinned workspace ref`: 404 on GET → POST body jq equals `.spec.template.ref.name=="spec-writer"`, `.spec.harnessRef.name=="kagent-default"`, `.spec.workspace.repositories[0] == {url, ref: BASE_SHA}`; subsequent GET returns Ready condition → exit 0.
  - `replaces an existing agent`: GET 200 → DELETE then POST.
  - `times out when agent never becomes Ready`: `READY_TIMEOUT_SECONDS=0 POLL_SECONDS=0` with NotReady response → exit non-zero, stderr contains conditions message/agent name.
  - `cleanup deletes the agent`; `cleanup ignores 404` (exit 0).
- [ ] Run tests → FAIL.
- [ ] Implement both scripts (jq-built JSON; polling loop on `.status.conditions[] | select(.type=="Ready" and .status=="True")`; DELETE before POST; 404 tolerated).
- [ ] Run tests → PASS; commit `feat(automation): manage ephemeral spec-writer agents`.

---

### Task 3: `scan-issues.sh` CronJob logic

**Files:**
- Create: `infrastructure/automation/scripts/scan-issues.sh`
- Test: `tests/automation/test-scan-issues.sh`

**Interfaces:**
- Env: GitHub App vars, `GH_APP_TOKEN_SCRIPT` (default `$(dirname)/gh-app-token.sh`), `REPO_FULL_NAME`, `LABEL` (default `ai-spec`), `BASE_BRANCH` (default `main`), `NAMESPACE` (default `factory-automation`), `KUBE_API`, `SA_TOKEN_PATH`, `SA_CA_PATH`, `MAX_RESTARTS` (default `3`).
- Uses GitHub: `GET /repos/$REPO/commits/$BASE_BRANCH` (`.sha`), `/issues?state=open&labels=$LABEL&per_page=100` (ignore entries with `.pull_request`), `/pulls?state=all&per_page=100` (match `.head.ref`), `/git/ref/heads/ai/spec-$n` (404 expected).
- Creates PipelineRun JSON: name `ai-spec-$n`, annotation `factory-automation/retries` (number string), params `repo-full-name`, `base-branch`, `base-sha`, `issue-number`, `issue-title`, `issue-body`, `pipelineRef.name=ai-spec`, `taskRunTemplate.serviceAccountName=ai-spec-runner`, workspace `work` 1Gi, timeouts 45m/40m/5m.

- [ ] Tests in `test-scan-issues.sh` (stub `curl` + `GH_APP_TOKEN_SCRIPT`):
  - creates `ai-spec-7` for eligible Issue; assert method POST URL `/apis/tekton.dev/v1/namespaces/factory-automation/pipelineruns`, JSON params exact values including title with `"`, newline, `$(touch PWNED)` and body with backticks; assert no `PWNED` file created.
  - ignores PR entries in issues list and Issues without label response; skips when any PR `.head.ref == "ai/spec-7"` exists.
  - skips when branch GET returns 200; skips when existing PipelineRun Succeeded condition status `True` or `Unknown`.
  - existing failed run + retries `0` → DELETE then POST with annotation `1`; retries `3` → no DELETE/POST.
  - POST returns 409 with failed existing run → same retry path; POST returns 409 with running run → skip.
- [ ] Run tests → FAIL.
- [ ] Implement script with small jq builders; per-issue errors logged and script exits 1 at end, but continues other issues.
- [ ] Run tests → PASS; commit `feat(automation): scan ai-spec issues and schedule tekton runs`.

---

### Task 4: `draft-spec.sh` kagent CLI invocation and prompt

**Files:**
- Create: `infrastructure/automation/scripts/draft-spec.sh`
- Test: `tests/automation/test-draft-spec.sh`

**Interfaces:**
- Env: `AGENT_NAME`, `ISSUE_NUMBER`, `ISSUE_TITLE`, `ISSUE_BODY`, `WORKSPACE` (default `/workspace`), `KAGENT_API_URL` (default `http://kagent-controller.kagent.svc.cluster.local:8083`), `KAGENT_NAMESPACE` (default `kagent`), `KAGENT_CLI_VERSION` (default `1.1.0`), `KAGENT_CLI_DOWNLOAD_BASE` (default `https://github.com/kagent-dev/kagent/releases/download`), `KAGENT_BIN` override for tests.
- Writes `$WORKSPACE/out/prompt.md`, `$WORKSPACE/out/agent-response.txt`, `$WORKSPACE/out/spec.md`.
- Commands: `kagent --api-url "$KAGENT_API_URL" -n "$KAGENT_NAMESPACE" agent session create --agent "$AGENT_NAME" --request-id "ai-spec-$ISSUE_NUMBER" -o json` → session id `jq -r .session.id`; then `agent invoke --session "$id" --file "$WORKSPACE/out/prompt.md"` (table output) redirected to `agent-response.txt`.

- [ ] Tests in `test-draft-spec.sh` (stub `kagent`, stub `curl`, stub `sha256sum`? use real sha256sum; fake binary downloaded by curl stub):
  - prompt.md contains issue number/title/body verbatim and the phrases "brainstorming", "Do not ask", "## Open questions", "docs/specs/issue-7.md".
  - response wrapped in ```` ```markdown ... ``` ```` is stripped into spec.md; raw file preserved; session create output `{"session":{"id":"abc"}}` parsed; invoke receives `--session abc --file ...`.
  - empty/whitespace response fails without writing spec.md.
  - checksum mismatch fails before invoking kagent.
  - response from `kagent` referencing unexpected extra trailing "Input required..." line is rejected or not treated as spec (strip only fenced wrapper; require spec starts with `# ` heading in publish).
- [ ] Run tests → FAIL.
- [ ] Implement (arch from `uname -m` → arm64/amd64; download to `$WORKSPACE/bin/kagent`; verify `.sha256`; prompt heredoc written to file; strip outer fence; fail if empty).
- [ ] Run tests → PASS; commit `feat(automation): draft spec via kagent spec-writer`.

---

### Task 5: `publish-spec.sh` Publisher with diff validation and Draft PR

**Files:**
- Create: `infrastructure/automation/scripts/publish-spec.sh`
- Test: `tests/automation/test-publish-spec.sh`

**Interfaces:**
- Env: GitHub App vars, `GITHUB_API_URL`, `REPO_FULL_NAME`, `ISSUE_NUMBER`, `BASE_BRANCH` (default `main`), `BASE_SHA`, `SPEC_FILE` (default `/workspace/out/spec.md`).
- Steps: validate spec (exists, non-empty, ≤262144 bytes, first non-empty line starts `# `); check PRs `state=all` for `.head.ref=="ai/spec-<n>"` → if exists log skip exit 0; check branch ref → 200 fail, 404 continue; GET base commit → `.tree.sha`; GET base tree recursive → assert `docs/specs/issue-<n>.md` absent; create blob (`openssl base64 -A`), tree with `base_tree` + single entry path `docs/specs/issue-<n>.md` mode `100644` type `blob`, commit parent `BASE_SHA`, ref `refs/heads/ai/spec-<n>`, PR `draft:true`, body = `Specification draft for #<n>.\n\n## Open questions\n\n<extracted section or None>`.

- [ ] Tests in `test-publish-spec.sh` (stub curl scripted responses by method+URL, record calls):
  - happy path asserts exact call sequence/payloads; tree has `base_tree` and one entry; PR JSON has `draft===true`, head `ai/spec-7`, base `main`, body contains extracted Open questions text; blob content decodes to spec.
  - extracts Open questions between `## Open questions` and next `## `; missing section → `None`.
  - rejects empty file, non-heading file, >262144 bytes — no GitHub calls beyond token mint (none).
  - rejects when base tree already has `docs/specs/issue-7.md` (modification case).
  - existing PR → exits 0, no tree/commit/PR creation; existing branch without PR → exits non-zero.
  - verifies new tree differs from base by exactly one added path (stub GET full new tree and assert check; mismatch fails without creating ref/PR).
- [ ] Run tests → FAIL.
- [ ] Implement script; commit `feat(automation): publisher commits single spec file and opens draft PR`.

---

### Task 6: AgentTemplate, kagent agent manifest refactor

**Files:**
- Create: `infrastructure/automation/spec-writer-agenttemplate.yaml`
- Modify: `infrastructure/kagent/spec-writer.yaml`
- Test: extend `tests/automation/test-manifests.sh` (Task 7 file; static checks can start here)

**Interfaces:**
- `AgentTemplate` `spec-writer` in namespace `kagent`: `description`, `modelConfig.name=openrouter-via-gateway`, `skills[0]` = brainstorming from `https://github.com/obra/superpowers.git` commit `522986dabe61efd8bee711a6ffe30df679cf6195` path `skills/brainstorming`, systemPrompt says unattended: never ask questions/stop for review; unresolved decisions under `## Open questions`.
- `infrastructure/kagent/spec-writer.yaml` Agent uses `spec.template.ref.name: spec-writer`, keeps `workspace.repositories[0]` pinned `aa2895abf31e2fed05e084787f513867f084d227`, `harnessRef.name: kagent-default`.

- [ ] Write failing static test: parse YAML (ruby stdlib yaml) assert template name/model/skill commit/prompt phrases; old agent template ref + workspace pin.
- [ ] Add template and refactor agent; run test PASS; commit `feat(gitops): add spec-writer agent template for automation`.

---

### Task 7: Tekton Pipeline, CronJob, RBAC, Kustomize, Argo CD wiring

**Files:**
- Create: `infrastructure/automation/{kustomization.yaml,namespace.yaml,rbac.yaml,cronjob-scan.yaml,pipeline-ai-spec.yaml,README.md}`
- Create: `gitops/projects/factory-automation.yaml`, `gitops/applications/factory-automation.yaml`
- Modify: `scripts/bootstrap-gitops.sh`, `scripts/verify-gitops.sh`, `scripts/bootstrap-automation.sh` (new), `tests/automation/test-manifests.sh`
- Test: `tests/automation/test-manifests.sh`

**Interfaces:**
- Kustomization lists all manifests + `configMapGenerator name: ai-spec-scripts files: [scripts/*.sh]` with `disableNameSuffixHash: true`; Namespace `factory-automation`.
- RBAC: SA `ai-spec-scanner` + Role/RoleBinding `tekton.dev/pipelineruns` get/list/create/delete in `factory-automation`; SA `ai-spec-runner` + Role/RoleBinding in `kagent` for `api.kagent.dev/agents` get/list/create/delete bound to `factory-automation/ai-spec-runner`.
- CronJob `ai-spec-scan`: image `alpine:3.22`, command `apk add --no-cache bash curl jq openssl ca-certificates >/dev/null && exec bash /scripts/scan-issues.sh`, env GitHub App vars from secret `github-app` + `REPO_FULL_NAME`, mounts ConfigMap; schedule/flags per Global Constraints.
- Pipeline `ai-spec`: params `repo-full-name`, `base-branch`, `base-sha`, `issue-number`, `issue-title`, `issue-body`; workspace `work`; Tasks `prepare-agent` → `draft` → `publish`; finally `cleanup-agent`; `taskRunTemplate.serviceAccountName: ai-spec-runner`; scripts ConfigMap mounted at `/scripts` in every Task; `publish` alone gets Secret env vars; draft uses `WORKSPACE=/workspace`, out dir.
- AppProject `factory-automation`: destinations `factory-automation` and `kagent`; whitelists Namespace (cluster), ConfigMap/ServiceAccount/Role/RoleBinding/CronJob/Pipeline/AgentTemplate.
- Application `factory-automation` (created by `factory-root`) path `infrastructure/automation`, automated prune+selfHeal; bootstrap/verify scripts include project.
- `scripts/bootstrap-automation.sh`: requires `$HOME/.config/asf/github-app/{app-id,installation-id,private-key.pem}` (`GITHUB_APP_DIR` override), stops exit 2 before kubectl if missing; dry-run/apply Secret `github-app` in `factory-automation` on `kind-ai-factory` using `kubeconfigs/local.yaml`.
- README documents prerequisite manual GitHub App creation, secret provisioning, verify commands, limitations from spec.

- [ ] Tests in `test-manifests.sh` (ruby YAML):
  - `kustomize build`? if kustomize available via `kubectl kustomize infrastructure/automation` assert ConfigMap includes all scripts and manifests parse.
  - CronJob schedule/concurrencyPolicy/Forbid/backoffLimit 0/restartPolicy Never/secret env only expected keys; command calls scan script; SA `ai-spec-scanner`.
  - Pipeline task order (prepare-agent→draft, draft→publish), finally cleanup-agent; params match; workspace; secret env appears ONLY in publish task; prepare/draft/cleanup have no secretKeyRef/secret volume; all Task scripts reference `/scripts/<file>` existing in kustomization; taskRunTemplate SA.
  - AgentTemplate checks from Task 6; AppProject destinations/whitelist and Application path/syncPolicy; bootstrap & verify scripts contain `factory-automation`.
  - `bootstrap-automation.sh` missing file guard stops before kubectl (stub kubectl touch marker like tests/bootstrap/guards.sh).
- [ ] Run tests → FAIL; implement manifests/scripts; run tests → PASS; `bash -n` scripts; commit `feat(gitops): wire ai-spec automation through argocd and tekton`.

---

### Task 8: Cluster validation and end-to-end acceptance

**Files:**
- Modify/verify: no new code unless bug found; docs in `infrastructure/automation/README.md`.

- [ ] Ask user manual vs automatic for applying the AppProject (expected: `bash ./scripts/bootstrap-gitops.sh` or `kubectl apply -f gitops/projects/factory-automation.yaml`); ask consent before any `git push` of the branch/commits.
- [ ] After consent and successful push, wait for Argo CD: `factory-root` creates Application `factory-automation`; `kubectl -n argocd get app factory-automation` → Synced/Healthy; `kubectl -n factory-automation get cronjob,pipeline,sa`; `kubectl -n kagent get agenttemplate spec-writer`.
- [ ] Prerequisite outside code: owner creates GitHub App (Issues read, Contents RW, Pull requests RW, no webhook), installs only on `biellukasz/factory-payment-demo`, puts `app-id`, `installation-id`, `private-key.pem` in `~/.config/asf/github-app/`; run `./scripts/bootstrap-automation.sh`.
- [ ] Create one PLN-limit Issue with label `ai-spec` and an ambiguous requirement; observe next minute CronJob Job → PipelineRun `ai-spec-<n>`; verify tasks succeed and `agenttemplate`-derived Agent had workspace ref equal to scanner `base-sha`; verify PR is Draft on `ai/spec-<n>` with files list exactly `docs/specs/issue-<n>.md` and body `Open questions` section; verify second scan creates no duplicate run/PR; verify cleanup deleted Agent.
- [ ] Negative checks: Issue without label ignored; no secret env in draft task pod (`kubectl -n factory-automation get pod ... -o yaml` inspect); failure retry/annotation behavior.

## Self-review notes

- Spec requirements map: Intent/Goals → Tasks 2–7; Constraints/Approaches → Tasks 1–7; Acceptance → Task 8; secret isolation → Task 7 static tests + Task 8 pod inspect; GitHub App attribution → Task 5 commit/PR via installation token.
- Review-focus tests: shell metacharacters (Task 3), empty/fenced draft (Tasks 4,5), API/base-tree mismatch (Task 5), branch/PR dedupe (Task 3 + Task 5), agent timeout/cleanup (Task 2 + Task 7).
- Interface names consistent across tasks: `ai-spec-<n>`, `ai/spec-<n>`, `docs/specs/issue-<n>.md`, `github-app`, `ai-spec-scripts`, `ai-spec-scanner`, `ai-spec-runner`, `factory-automation/retries`, `GH_APP_TOKEN_SCRIPT`, `KAGENT_*`.
