# Local environment preflight

Use a fresh Bash or Zsh terminal for the lab. Review the checkout before
sourcing it. Both `activate.sh` and `versions.env` run in your current shell.
Close the terminal to discard the session settings.

## Prerequisites

Install Docker with a running local Linux engine, Bash, kind, kubectl, Helm
and jq. See [versions.env](../versions.env) for the expected CLI versions.
The initial workstation used macOS ARM64 and Docker Desktop. Linux support
still needs a native test.

From the repository root, run these commands in order.

```bash
source ./activate.sh && ./scripts/doctor.sh
```

Sourcing sets the variables in this terminal. Running the activation file
as a child process cannot update the parent shell. In CI, source it in
the same step that runs the doctor.

## What changes in the shell

| Setting | Value |
| --- | --- |
| FACTORY_HOME | Physical checkout path, derived from the activation file |
| FACTORY_CLUSTER | ai-factory |
| KUBECONFIG | `$FACTORY_HOME/kubeconfigs/local.yaml` |
| DOCKER_CONTEXT | `desktop-linux` on macOS, `default` elsewhere |
| PATH | Includes the checkout's ignored `bin/` for local CLI overrides |

If your Docker engine uses another local context, export
`FACTORY_DOCKER_CONTEXT` before activation. The doctor requires an absolute
Unix socket endpoint. It reads the Docker server version without starting
containers. Activation leaves the default Docker context and the user's
global kubeconfig files untouched.

## Reading the result

- **Exit 0** means the local prerequisites passed. A missing lab kubeconfig
  is expected before first creation. The doctor reports it as INFO.
- **Exit 2** means a prerequisite failed. Resolve the reported issue
  before continuing. Activation and preflight create no cluster resources.

The doctor compares kind, kubectl and Helm against the exact CLI pins.
It ignores Helm build metadata. Docker and jq are checked for availability.
Kubernetes and Cilium versions are intended installation targets, not
measurements of the running cluster.

When the lab kubeconfig exists, the doctor checks the local file for one
context named `kind-ai-factory`, one referenced cluster and an HTTPS API
endpoint on `127.0.0.1` with an explicit port. It rejects symlinked lab
files and directories. This metadata check does not authenticate a server
or verify cluster health. Use only a trusted kubeconfig.

## Troubleshooting

| Symptom | Next step |
| --- | --- |
| Unexpected environment | Open a fresh shell in this checkout and source the activation file again. |
| Docker unavailable | Start the local engine and verify the selected context and socket permissions. |
| Wrong kubectl version | Place a verified matching executable in `bin/kubectl`, then activate in a fresh shell. |
| Empty or unexpected kubeconfig | Check the lab file locally. Keep work credentials separate. |
| Nodes remain NotReady | Review the [cluster networking notes](../clusters/README.md). Check the [bootstrap steps](bootstrap.md). |

See [ADR-0004](adr/0004-local-environment-bootstrap.md) for the bootstrap decision.
