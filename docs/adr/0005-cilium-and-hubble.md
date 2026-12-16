# ADR-0005: Use Cilium and Hubble for Network Isolation and Verification

## Status

Accepted

## Date

2026-12-16

## Context

The builder must reach the internal Git service while the reviewer stays
unreachable over HTTP. A timeout alone cannot tell us whether a policy
blocked the connection, DNS failed, or the reviewer had no working backend.

We need a network plugin that enforces Kubernetes NetworkPolicy and a way
to observe why a connection failed across the four kind nodes. This record
documents an earlier local experiment. Only Cilium and Hubble ran in the
lab. The other options were evaluated from documentation.

## Decision Drivers

- Enforce default-deny egress and narrow exceptions using standard policies.
- Distinguish a policy denial from an unavailable service in an automated gate.
- Inspect traffic across workers through both a CLI and a visual interface.
- Keep the existing kube-proxy setup and minimize changes to the kind cluster.

## Considered Options

| Option | Policy enforcement and visibility | Implication for this lab |
| --- | --- | --- |
| Cilium with Hubble | Cilium enforces policies in its eBPF datapath. Hubble exports flow verdicts and drop reasons through Relay. | The prototype matched a policy denial to the tested traffic using the CLI. The UI helped inspect cross-node flows. |
| Calico | Calico enforces Kubernetes policies. Goldmane exposes aggregated flow logs over gRPC and Whisker displays them. | A viable alternative. We would need to validate how aggregation affects attribution to a single test and adapt the verifier. |
| Flannel | Flannel provides cross-node transport. Its Helm chart can install a separate network policy controller. | We would also need to select and validate a source of policy denial evidence. |
| Default kind networking (kindnetd) | kind provides basic connectivity through standard CNI plugins and routes. | A useful connectivity baseline. We have no validated way to obtain the required denial evidence from this setup alone. |

## Decision

Use Cilium for Pod networking and policy enforcement. Use Hubble Relay
to collect observations from all workers, the Hubble CLI for the local
gate, and Hubble UI for interactive diagnosis. Keep the traffic contract
in standard Kubernetes NetworkPolicy resources so that another provider
can be evaluated against the same rules.

The [kind configuration](../../clusters/kind-config.yaml) disables the
default CNI. Install Cilium after the API server is reachable and before
waiting for all nodes to become ready. The bootstrap process must be able
to complete this step without an in-cluster GitOps controller.

The local prototype uses the following settings. The Cilium release target
lives in [versions.env](../../versions.env). The Helm values and gate script
will enter version control in separate changes.

| Setting | Local choice | Rationale |
| --- | --- | --- |
| IP allocation | Kubernetes IPAM | Use the Pod CIDRs assigned to nodes by Kubernetes. |
| Routing | VXLAN tunnel | Carry Pod traffic across workers without configuring host routes for each Pod subnet. |
| Service routing | kube-proxy retained | Evaluate policy enforcement without changing the existing Service implementation. |
| Operator | One replica | Limit local resource use at the cost of redundancy. |
| Observability | Hubble, Relay and UI enabled | Support automated evidence collection and manual investigation. |

### Verification contract

For the negative HTTP test, check DNS and ready endpoints first. A valid
HTTP response from the reviewer, including a 4xx or 5xx, violates the
isolation contract. A timeout counts as a pass only when a matching flow
has verdict `DROPPED` and reason `POLICY_DENIED`. Correlate by the test time
window, builder Pod and IP, current reviewer endpoint IPs, and TCP port 80.

| Observation | Gate outcome |
| --- | --- |
| Git returns HTTP 200 and reviewer denial is confirmed after successful preflight | PASS (0) |
| The builder receives an HTTP response from the reviewer | FAIL (1) |
| Missing prerequisites, unavailable Relay or inconclusive evidence | ERROR (2) |

Both FAIL and ERROR stop the pipeline. An infrastructure error alone
does not justify asking the builder to rewrite code.

## Consequences

### Positive

A reviewer can inspect the reason behind a negative test. The automated
gate and the UI draw on the same observations. Standard policies keep the
traffic rules separate from the Hubble-specific evidence parser.

### Negative

The lab must install and maintain a CNI and Relay before running the gate.
Changing the telemetry provider requires validating its evidence format
and updating the verifier.

### Risks and Limitations

- Two concurrent requests from the same builder to the same endpoint can
  match the same time window. Use one test per builder until the gate can
  distinguish individual connections.
- Hubble reports observations from the enforcement datapath. A separate
  verifier must control evidence collection and storage before we can
  trust reports from workloads running untrusted code.
- Node readiness and a ready endpoint do not prove application health.
  An independent positive control for the reviewer remains future work.
- The mock Git server uses HTTP on port 80. The test covers reachability
  only. It does not validate Git authentication or repository permissions.

## Validation

### Acceptance Criteria

- [x] All four nodes reached Ready and Hubble Relay reported 4/4 connected.
- [x] The builder resolved both service names and reached mock Git over HTTP.
- [x] The reviewer request timed out with a matching policy denial.
- [x] Removing ready reviewer endpoints stopped verification with exit 2.
- [x] Allowing reviewer access produced exit 1 and rollback restored exit 0.
- [x] An unavailable Relay stopped verification with exit 2.
- [ ] Reproduce the results from a clean checkout with versioned Helm values.
- [ ] Confirm that concurrent probes cannot share a denial event.

### Related Experiments

FI-001 removed the reviewer replicas and restored them (0 → 2 → 0).
FI-002 temporarily allowed builder-to-reviewer HTTP traffic (0 → 1 → 0).
The Relay outage occurred during local setup. These results come from
the original lab session. No comparative performance tests were run.

## Related Decisions

- [ADR-0001 — Local Kubernetes development](0001-local-kubernetes.md)
- [ADR-0002 — Kubernetes environment isolation](0002-kubernetes-environment-isolation.md)
- [ADR-0003 — Multi-node topology](0003-multi-node-cluster-topology.md)
- [ADR-0004 — Local environment bootstrap](0004-local-environment-bootstrap.md)

## References

- [Cilium installation on kind](https://docs.cilium.io/en/stable/installation/kind/)
- [Hubble architecture](https://docs.cilium.io/en/stable/observability/hubble/)
- [Cilium flow API and drop reasons](https://github.com/cilium/cilium/blob/main/api/v1/flow/flow.proto)
- [Calico Kubernetes network policy](https://docs.tigera.io/calico/latest/network-policy/get-started/kubernetes-policy/kubernetes-policy-basic)
- [Calico Goldmane and Whisker](https://docs.tigera.io/calico/latest/observability/enable-whisker)
- [Flannel network policy options](https://github.com/flannel-io/flannel#network-policy)
- [kind default networking](https://kind.sigs.k8s.io/docs/user/configuration/#disable-default-cni)
