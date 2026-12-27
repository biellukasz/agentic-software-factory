#!/usr/bin/env bash

set -euo pipefail

readonly CONTEXT="kind-ai-factory"
readonly NAMESPACE="factory-builders"
readonly BUILDER_SELECTOR="app=mock-builder,workload-kind=deployment"

readonly GIT_HOST="mock-git.factory-internal.svc.cluster.local"
readonly REVIEWER_HOST="mock-reviewer.factory-reviewers.svc.cluster.local"

# Resolve the repository root independently of the working directory.
PROJECT_ROOT="$(CDPATH= cd -- "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)"

readonly PROJECT_ROOT
readonly EXPECTED_KUBECONFIG="$PROJECT_ROOT/kubeconfigs/local.yaml"

readonly REVIEWER_NAMESPACE="factory-reviewers"
readonly REVIEWER_SERVICE="mock-reviewer"

source "$PROJECT_ROOT/scripts/lab.sh" || exit 2

close_relay() {
    if [[ -n ${relay_pid:-} ]]; then
        kill "$relay_pid" 2>/dev/null || true
        wait "$relay_pid" 2>/dev/null || true
    fi
    rm -f -- "$relay_log"
}

check_hubble() {
    command -v hubble >/dev/null || stop "Install the Hubble CLI"
    relay_log=$(mktemp)
    trap close_relay EXIT
    # Ask kubectl to choose a free loopback port for this test only.
    kubectl --kubeconfig "$EXPECTED_KUBECONFIG" --context "$CONTEXT" \
        -n kube-system port-forward --address 127.0.0.1 svc/hubble-relay :80 \
        >"$relay_log" 2>&1 &
    relay_pid=$!
    for ((attempt=0; attempt<20; attempt++)); do
        kill -0 "$relay_pid" 2>/dev/null || break
        HUBBLE_SERVER=$(awk '/^Forwarding from 127[.]0[.]0[.]1:/ {print $3; exit}' "$relay_log")
        if [[ -n "$HUBBLE_SERVER" ]] && hubble status --server "$HUBBLE_SERVER" >/dev/null 2>&1; then
            echo "Hubble Relay OK"
            return
        fi
        sleep 1
    done
    cat "$relay_log" >&2
    stop "Hubble Relay unavailable"
}

check_builder() {
    echo "Checking builder..."

    if ! POD=$(
        lab_kubectl get pods -n "$NAMESPACE" -l "$BUILDER_SELECTOR" -o json |
            jq -er '
                [.items[]
                 | select(.metadata.deletionTimestamp == null and .status.phase == "Running")
                 | select(any(.status.conditions[]?; .type == "Ready" and .status == "True"))
                 | .metadata.name]
                | if length == 1 then .[0] else empty end
            '
    ); then
        stop "Expected exactly one ready builder Pod ($BUILDER_SELECTOR)"
    fi
    readonly POD
    echo "Builder OK: $POD"
}

check_service_endpoints() {
    local namespace="$1"
    local service="$2"
    local ready_count

    echo "Checking endpoints for $namespace/$service..."

    if ! ready_count=$(
        lab_kubectl get endpointslices \
            -n "$namespace" \
            -l "kubernetes.io/service-name=$service" \
            -o json |
        jq -e '
            [
                .items[].endpoints[]?
                | select(
                    .conditions.ready == true
                    and .conditions.terminating != true
                )
            ] | length
        '
    ); then
        echo "ERROR: Cannot retrieve endpoints for $service" >&2
        exit 2
    fi

    if (( ready_count < 1 )); then
        echo "ERROR: No ready endpoints for $service" >&2
        exit 2
    fi

    echo "OK: $service has $ready_count ready endpoint(s)"
}

builder_exec() {
    lab_kubectl exec \
        -n "$NAMESPACE" \
        "$POD" \
        -- "$@"
}


test_dns() {
    local test_id="$1"
    local host="$2"
    local output

    echo "[$test_id] Testing DNS for $host"

    if ! output=$(
        builder_exec timeout 8 nslookup "$host" 2>&1
    ); then
        echo "[$test_id] ERROR: DNS resolution failed" >&2
        echo "$output" >&2
        exit 2
    fi

    echo "[$test_id] PASS: DNS resolved"
}


test_allowed_http() {
    local test_id="$1"
    local host="$2"
    local output

    echo "[$test_id] Testing HTTP access to $host"

    if ! output=$(
        builder_exec wget \
            -T 5 \
            -t 1 \
            -S \
            -O /dev/null \
            "http://$host" 2>&1
    ); then
        echo "[$test_id] ERROR: HTTP request failed" >&2
        echo "$output" >&2
        exit 2
    fi

    if ! grep -Eq 'HTTP/[0-9.]+ 200([[:space:]]|$)' <<< "$output"; then
        echo "[$test_id] FAIL: Expected HTTP 200" >&2
        echo "$output" >&2
        exit 1
    fi

    echo "[$test_id] PASS: HTTP 200"
}


get_reviewer_ips() {
    lab_kubectl get endpointslices \
        -n "$REVIEWER_NAMESPACE" \
        -l "kubernetes.io/service-name=$REVIEWER_SERVICE" \
        -o json |
    jq -ce '
        [
            .items[].endpoints[]?
            | select(
                .conditions.ready == true
                and .conditions.terminating != true
              )
            | .addresses[]
        ]
        | unique
        | select(length > 0)
    '
}

test_denied_http() {
    local test_id="$1"
    local host="$2"

    local reviewer_ips
    local builder_ip
    local started_at
    local output
    local flows
    local evidence

    echo "[$test_id] Testing denied HTTP access to $host"

    if ! reviewer_ips=$(get_reviewer_ips); then
        echo "[$test_id] ERROR: Cannot resolve reviewer endpoints" >&2
        exit 2
    fi

    if ! builder_ip=$(
        lab_kubectl get pod "$POD" \
            -n "$NAMESPACE" \
            -o jsonpath='{.status.podIP}'
    ) || [[ -z "$builder_ip" ]]; then
        echo "[$test_id] ERROR: Cannot resolve builder IP" >&2
        exit 2
    fi

    started_at=$(date -u +"%Y-%m-%dT%H:%M:%SZ")

    if output=$(
        builder_exec wget \
            -T 5 \
            -t 1 \
            -S \
            -O /dev/null \
            "http://$host" 2>&1
    ); then
        echo "[$test_id] FAIL: Unexpected HTTP access" >&2
        exit 1
    fi

    if grep -Eq 'HTTP/[0-9.]+ [0-9]{3}' <<< "$output"; then
        echo "[$test_id] FAIL: HTTP response received" >&2
        echo "$output" >&2
        exit 1
    fi

    if ! grep -Eqi 'timed out|timeout' <<< "$output"; then
        echo "[$test_id] ERROR: Unexpected request failure" >&2
        echo "$output" >&2
        exit 2
    fi

    echo "[$test_id] Connection timed out"
    echo "[$test_id] Collecting Hubble evidence..."

    for ((attempt=0; attempt<5; attempt++)); do
        sleep 1
        if ! flows=$(
            hubble observe \
                --server "$HUBBLE_SERVER" \
                --from-pod "$NAMESPACE/$POD" \
                --verdict DROPPED \
                --since "$started_at" \
                -o json
        ); then
            echo "[$test_id] ERROR: Cannot retrieve Hubble flows" >&2
            exit 2
        fi

        if ! evidence=$(
            jq -sc \
                --arg src "$builder_ip" \
                --argjson targets "$reviewer_ips" '
                [
                    .[]
                    | .flow
                    | select(.verdict == "DROPPED")
                    | select(
                        (.drop_reason_desc // .dropReasonDesc)
                        == "POLICY_DENIED"
                      )
                    | select(.IP.source == $src)
                    | select(
                        .IP.destination as $dst
                        | $targets
                        | index($dst) != null
                      )
                    | select(
                        (.l4.TCP.destination_port
                         // .l4.TCP.destinationPort) == 80
                      )
                ]
            ' <<< "$flows"
        ); then
            echo "[$test_id] ERROR: Cannot parse Hubble flows" >&2
            exit 2
        fi

        if jq -e 'length > 0' <<< "$evidence" >/dev/null; then
            echo "[$test_id] PASS: Policy denial confirmed"
            return
        fi
    done
    stop "[$test_id] Missing policy denial evidence"
}

echo "========================================"
echo "  AI FACTORY - NETWORK ISOLATION GATE"
echo "========================================"

preflight
require_target
check_builder
check_hubble

check_service_endpoints "factory-internal" "mock-git"
check_service_endpoints "factory-reviewers" "mock-reviewer"

echo
echo "Running network contract tests..."
echo

test_dns "NET-001" "$GIT_HOST"
test_dns "NET-002" "$REVIEWER_HOST"

test_allowed_http "NET-003" "$GIT_HOST"
test_denied_http "NET-004" "$REVIEWER_HOST"

echo
echo "========================================"
echo "  NETWORK ISOLATION GATE: PASS"
echo "========================================"

exit 0
