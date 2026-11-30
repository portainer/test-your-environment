#!/bin/sh
# Part of test-your-environment - non-destructive Kubernetes checks.
# Runs only inside the dedicated namespace created by check-kubernetes.sh.
#
# Does the CNI actually enforce NetworkPolicy?
#
#   1. Start a web pod, a Service and a client pod in the check namespace
#   2. Confirm the client can reach the web pod through the Service
#   3. Apply a default-deny ingress NetworkPolicy to the check namespace
#   4. Confirm the same request is now blocked
#
# If traffic still flows after step 3, the API server accepted the policy
# but nothing enforces it. All traffic stays inside the check namespace.

CHECK_DIR=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
MANIFESTS="$CHECK_DIR/../manifests"
. "$CHECK_DIR/../../lib/common.sh"
. "$CHECK_DIR/../../lib/kubernetes.sh"

k8s_require_namespace

LABEL="NetworkPolicy"

# try_fetch - one request from client to http://web. Succeeds only if the
# page body came back.
try_fetch() {
    kc exec client -- wget -q -O- -T 5 http://web 2>/dev/null | grep -q '^ok$'
}

# 1. Workload
if ! OUT=$(kc create -f "$MANIFESTS/test-netpol-workload.yaml" 2>&1); then
    result UNKNOWN "$LABEL" "test pods not admitted - $(k8s_refusal_reason "$OUT")"
    exit 0
fi
if ! kc wait --for=condition=Ready pod/web pod/client --timeout=120s >/dev/null 2>&1; then
    WAITING=$(kc get pods -o 'jsonpath={.items[*].status.containerStatuses[0].state.waiting.reason}' 2>/dev/null)
    result UNKNOWN "$LABEL" "test pods not ready within 120s ${WAITING:+($WAITING)}"
    exit 0
fi

# 2. Baseline: traffic must flow before the policy, or the test means nothing.
#    Allow a few attempts for Service endpoints and DNS to settle.
FLOWED=0
for _ in 1 2 3 4 5 6; do
    if try_fetch; then FLOWED=1; break; fi
    sleep 3
done
if [ "$FLOWED" -ne 1 ]; then
    result UNKNOWN "$LABEL" "baseline traffic did not flow before the policy - cannot assess"
    exit 0
fi

# 3. Default-deny ingress
if ! OUT=$(kc create -f "$MANIFESTS/test-netpol-deny.yaml" 2>&1); then
    result UNKNOWN "$LABEL" "could not create NetworkPolicy - $(first_line "$OUT")"
    exit 0
fi

# 4. Traffic must now be blocked. Allow time for the CNI to program the rule.
for _ in 1 2 3 4 5; do
    sleep 3
    if ! try_fetch && ! try_fetch; then
        result ENFORCED "$LABEL" "default-deny blocks traffic (CNI enforces)"
        exit 0
    fi
done

result UNENFORCED "$LABEL" "traffic still flows after default-deny - CNI does not enforce NetworkPolicy"
