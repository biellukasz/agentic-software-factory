# ADR-0004: Use Shell Scripts for Local Environment Bootstrap

## Status

Accepted

## Date

2026-12-16

## Context

A contributor needs to select the lab kubeconfig in an interactive terminal.
A CI job needs to run the same setup from a clean process. The distinction
matters because environment changes in a child process end when it exits.

The existing local prototype loads `versions.env` from `activate.sh`.
This decision records the activation approach retrospectively and sets
the direction for provisioning. Both files shipped after the original decision.

## Decision Drivers

- Keep the first setup easy to inspect and repeat on macOS and Linux.
- Preserve the dedicated kubeconfig requirement from ADR-0002.
- Make each step runnable from a fresh shell in CI.
- Make failures visible before any changes reach a cluster.

## Considered Options

| Option | Useful for | Cost or limitation in this lab |
| --- | --- | --- |
| Bash scripts with a Bash/Zsh activation file | Sourcing variables into the current terminal and calling existing CLIs directly | Requires careful quoting, explicit error handling, and tests in both shells |
| GNU Make and a Makefile | Named targets and file dependencies | Recipe lines normally run in separate shells. A target cannot activate the caller's terminal |
| Task and a Taskfile | Declarative prerequisites, checks, and task dependencies | Adds a tool to install before first use. Task environment changes stay within its processes |
| Go CLI | Typed configuration, API clients, and unit-tested workflows | Requires a build toolchain or published binaries for each platform. Interactive exports still need shell integration |

## Decision

Use a small activation file compatible with Bash and Zsh. Use standalone
Bash scripts for provisioning steps as they are introduced. Keep the
underlying commands visible in the tutorials.

### Interactive activation

Contributors source `./activate.sh` from the repository root or use its
absolute path from another directory. Activation resolves the project
root from the file location, reads version settings, selects the lab
kubeconfig, and prepends the local binary directory once. It must leave
the working directory unchanged and perform no cluster operations.

### Provisioning and CI

Each entry point must initialize its own environment or fail before
calling an infrastructure tool. A previous terminal session or CI step
cannot supply required state implicitly.

1. Check tools, versions, and the intended Docker environment.
2. On first creation, tell kind to write only to the project-local
   `kubeconfigs/local.yaml`. The file may be absent on a fresh checkout.
3. Before managing an existing cluster, require the dedicated file and
   the expected context. Pass both explicitly to Kubernetes clients.
4. Install Cilium before waiting for all four nodes to become ready.
5. Report any failed step and stop. Never delete or recreate an existing
   cluster as an implicit recovery action.

The first release can document these steps individually. Add a task
runner when repeated command sequences become difficult to maintain.
Evaluate Go when setup requires API reconciliation or structured retries.
The verifier can use Go independently of this decision.

## Consequences

### Positive

Contributors can inspect each command and reuse the scripts in CI
without first installing a task runner or compiling a project binary.

### Negative

The project maintains a small cross-shell interface. Shell error
handling and platform-specific commands need explicit tests.

### Risks and Limitations

Sourcing a file executes code with the developer's permissions.
Review both the activation file and its version file before sourcing
a checkout. A matching path and context alone cannot authenticate a
cluster. Keep developer credentials outside agent workloads.

The prototype assumes Docker Desktop's `desktop-linux` context.
Check that assumption before claiming support for other runtimes.

## Validation

### Acceptance Criteria

- [x] Bash and Zsh can source the local prototype from outside the repository.
- [x] Activation selects the project kubeconfig and preserves the working directory.
- [x] Sourcing twice leaves PATH unchanged after the first activation.
- [x] A clean checkout contains all required activation files.
- [ ] A fresh CI process can run the documented bootstrap.
- [x] Provisioning rejects an unexpected target before modifying resources.
- [ ] A second provisioning run preserves an existing lab cluster.

The first three checks used isolated Bash and Zsh processes on macOS
with an initial KUBECONFIG of `/dev/null`. They exercised the local
prototype. They did not create or query a cluster.

The [guard tests](../../tests/bootstrap/guards.sh) exercise argument and
kubeconfig path checks with stubbed infrastructure commands.

### Related Experiments

FI-004 tested how the network gate handles a missing or unexpected
kubeconfig. Provisioning needs its own equivalent checks.

## Related Decisions

- [ADR-0001 — Local Kubernetes development](0001-local-kubernetes.md)
- [ADR-0002 — Kubernetes environment isolation](0002-kubernetes-environment-isolation.md)
- [ADR-0003 — Multi-node cluster topology](0003-multi-node-cluster-topology.md)

## References

- [Bash reference manual, shell builtins](https://www.gnu.org/software/bash/manual/bash.pdf#page=58)
- [GNU Make, recipe execution](https://www.gnu.org/s/make/manual/make.pdf#page=60)
- [Task guide](https://taskfile.dev/docs/guide)
- [Go, compile and install an application](https://go.dev/doc/tutorial/compile-install)
