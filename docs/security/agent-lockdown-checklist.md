# Agent security controls to verify

Adapted from the user-supplied LinkedIn notes “15 controls for locking down AI Agents”, part 2. Author and original post URL were not supplied.

**Status — all checks pending.** These are test objectives for kagent, Agent Substrate and agentgateway. The notes describe possible defaults and responses. Verify them against each pinned release, edition, harness and deployed policy before relying on them. This checklist does not change ASF-019.

## v0.3.0 — Runtime and identity

- [ ] **01 Supply chain pinning.** Record the resolved harness image digest, skill and plugin Git SHAs or S3 version IDs. Check that changing a mutable reference cannot silently replace reviewed content.
- [ ] **02 Resource limits.** Verify per-agent CPU and memory limits under a bounded workload. Observe suspension after a turn separately from enforcement of a wall-clock timeout.
- [ ] **03 Code sandboxing.** Identify the actual isolation backend (e.g. gVisor or microVM). Use synthetic markers to verify separation from the host and sibling sessions.
- [ ] **04 Least privilege.** Inspect the effective UID and capabilities. Confirm that forbidden capabilities such as SYS_ADMIN are rejected.
- [ ] **09 Scoped delegation.** Pass a narrow task to a subagent. Check whether a synthetic marker from unrelated parent history reaches it.
- [ ] **13 Caller access control.** Test anonymous, authorized and unauthorized callers. Verify identity enforcement for agent invocation and cross-user session access. Record whether a foreign session returns 404.
- [ ] **14 Session privacy.** Verify ownership, long-term memory defaults and actual idle expiry. Check the reported seven-day default separately from snapshot and backup retention.

## v0.4.0 — Connectivity and authorization

- [ ] **05 Model authorization.** Test one permitted and one denied model per role. Check the reported 403 and confirm that denied requests never reach the test provider.
- [ ] **06 Spend budgets.** Use simulated usage to test token and USD budgets by virtual key, user and group. Separate rate limiting from budget exhaustion. Check blocking mode and the reported 429.
- [ ] **07 Tool allowlists.** Check both MCP tool discovery and direct invocation for each role. Verify effective gateway enforcement even when a harness exposes the entire server.
- [ ] **08 Content guardrails.** Use synthetic sensitive values in prompts, responses, tool arguments and results. Verify masking or rejection at each configured boundary.
- [ ] **10 Egress control.** Establish the default policy, then allow one destination through EgressPolicy. Confirm a denied destination with enforcement evidence. Record Cilium and Substrate observations separately.
- [ ] **11 Credential injection.** Use a disposable test credential. Verify placeholder replacement only for the intended destination and absence of the real value from agent-visible state, logs and snapshots.
- [ ] **12 Human approval.** Exercise an MCP binding with requireApproval. Confirm no side effects while pending, rejected or expired, and exactly one intended action after approval. Keep PR approval independent.

## v0.5.0 — Observability

- [ ] **15 Telemetry redaction.** Check content capture defaults. Trace synthetic markers through logs, spans and exports. Verify that one user cannot view another user's traces.

## Evidence per check

Record the control ID, version and harness, policy revision, expected and observed behavior, sanitized evidence link and date. Use PASS, FAIL, INCONCLUSIVE or UNSUPPORTED. Missing evidence cannot establish a pass. Document compensating controls and retest after upgrades. Apply relevant safeguards before the first sensitive operation, even if the full experiment comes later.
