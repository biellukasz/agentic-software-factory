# Network isolation lab

Can a builder reach internal Git while being unable to contact a reviewer?
Two nginx Services stand in for Git and the reviewer. A BusyBox Pod on
the factory worker acts as the builder. The test exercises DNS and HTTP,
not repository authorization, code generation or a production sandbox.

## Run or restore

Use a trusted checkout, the [pinned tools](../../versions.env), Docker and
the Hubble CLI (tested with 1.20.5). Run from the repository root in Bash
or Zsh. Stop at the first error.

```bash
source ./activate.sh &&
  ./scripts/bootstrap.sh &&
  ./scripts/restore-lab.sh &&
  ./tests/network/test-isolation.sh
```

Bootstrap prepares the cluster. Restore applies the namespaces, default
denial, DNS and Git exceptions, then the workloads. It checks for extra
Kubernetes NetworkPolicies in the builder namespace before starting Pods.
File numbers reflect the original teaching sequence. Use the script for
recovery rather than applying the whole directory alphabetically.

The gate opens a temporary loopback port to Hubble Relay and closes it
on exit. Run a single probe at a time. Concurrent requests from the same
builder to the same destination can produce ambiguous evidence.

| Probe | Required observation |
| --- | --- |
| NET-001 | Builder resolves the Git service |
| NET-002 | Builder resolves the reviewer service |
| NET-003 | Git returns HTTP 200 |
| NET-004 | Reviewer request times out and Hubble reports a matching TCP/80 policy denial |

Exit 0 means all four checks passed. Exit 1 indicates an unexpected HTTP
result. Exit 2 indicates a missing prerequisite or inconclusive evidence.
Stop on any nonzero exit. A timeout alone cannot prove isolation.

## Recovery limits

The standalone mock builder sleeps for 24 hours with restart policy Never.
If it has completed or failed, inspect it first. To replace only that
disposable Pod, run the following in an activated lab terminal.

```bash
kubectl --kubeconfig "$FACTORY_HOME/kubeconfigs/local.yaml" --context kind-ai-factory \
  -n factory-builders delete pod mock-builder &&
  ./scripts/restore-lab.sh
```

The DNS exception permits queries to CoreDNS. It does not restrict domain
names. See [ADR-0005](../../docs/adr/0005-cilium-and-hubble.md) for additional
limitations and the [failure experiments](../../experiments/network/README.md)
for how we tested the gate.
