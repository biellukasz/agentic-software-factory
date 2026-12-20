# Network gate experiments

Use only the disposable [local lab](../../labs/01-network-policies/README.md).
Start from a passing gate. The experiment manifest deliberately weakens
isolation and is excluded from normal bootstrap and restoration.

| Experiment | Temporary change | Observed exit codes before, during and after rollback |
| --- | --- | --- |
| FI-001 | Scale mock-reviewer from one replica to zero, then back to one | 0 → 2 → 0 |
| FI-002 | Add [a builder-to-reviewer exception](fi-002-allow-reviewer.yaml), then remove it | 0 → 1 → 0 |

These results came from the initial manual lab. FI-001 checks that a missing
backend cannot count as proof of isolation. FI-002 checks that receiving an
HTTP response from the reviewer fails the gate. NetworkPolicy allows are
additive, so the exception opens the path even with default denial present.

After an interrupted experiment, restore the reviewer replica count and
remove the temporary policy before running the baseline again. Check the
active lab first. These recovery commands assume the standard mock workloads.

```bash
source ./activate.sh && ./scripts/verify.sh &&
  kubectl --kubeconfig "$KUBECONFIG" --context kind-ai-factory \
    delete -f experiments/network/fi-002-allow-reviewer.yaml --ignore-not-found &&
  ./scripts/restore-lab.sh &&
  ./tests/network/test-isolation.sh
```
