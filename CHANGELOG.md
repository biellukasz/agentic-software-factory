# Changelog

## v0.1.0 — Local Kubernetes Foundations (2026-12-20)

The first lab release includes a four-node kind cluster, a dedicated
kubeconfig, pinned CLI checks, Cilium and Hubble, and a repeatable
[network isolation exercise](labs/01-network-policies/README.md).

- Bootstrap downloads the pinned chart into a temporary directory with
  an isolated Helm cache. No preconfigured chart repository is required.
- The lab restore command installs policies before starting the mock builder.
- The network gate manages its own Relay connection and checks actual
  denial evidence. Two failure experiments document the error paths.

### Validation scope

On macOS ARM64, a second bootstrap preserved the kube-system namespace UID,
node UIDs, Docker container IDs, Cilium overrides and Helm revision 1.
All four network checks passed on the restored lab. The chart download,
lint and render were tested with an empty cache. The full fresh-cluster
installation was not repeated after the cache fix.

This release contains mock workloads. It does not recover persistent
application data or automatically replace missing kind nodes.
