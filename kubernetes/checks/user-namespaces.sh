#!/bin/sh
# Part of test-your-environment - non-destructive Kubernetes checks.
# Runs only inside the dedicated namespace created by check-kubernetes.sh.
#
# Does hostUsers: false actually remap UID 0?
#
# Starts one pod with hostUsers: false that prints /proc/self/uid_map and
# exits. A remapped range (e.g. "0 1745813504 65536") means user namespaces
# are active. The identity map ("0 0 4294967295") means they are not.

CHECK_DIR=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
MANIFESTS="$CHECK_DIR/../manifests"
. "$CHECK_DIR/../../lib/common.sh"
. "$CHECK_DIR/../../lib/kubernetes.sh"

k8s_require_namespace

LABEL="User namespaces"
POD=check-userns

if ! OUT=$(kc create -f "$MANIFESTS/test-userns.yaml" 2>&1); then
    case "$OUT" in
        *"cannot create resource"*)
            result ERROR "$LABEL" "RBAC: current user may not create pods in $CHECK_NAMESPACE" ;;
        *)
            result PARTIAL "$LABEL" "test pod not admitted - $(k8s_refusal_reason "$OUT")" ;;
    esac
    exit 0
fi

# If the UserNamespacesSupport feature gate is off, the API server silently
# drops the field and the pod runs in the host user namespace.
HOSTUSERS=$(kc get pod "$POD" -o 'jsonpath={.spec.hostUsers}' 2>/dev/null)
if [ "$HOSTUSERS" != "false" ]; then
    result INACTIVE "$LABEL" "hostUsers: false dropped by API server - feature not enabled"
    exit 0
fi

if ! k8s_wait_pod "$POD" 120; then
    if [ -n "$K_WAITING" ]; then
        MSG=$(kc get pod "$POD" -o 'jsonpath={.status.containerStatuses[0].state.waiting.message}' 2>/dev/null)
        result PARTIAL "$LABEL" "pod could not start ($K_WAITING) - $(first_line "$MSG")"
    else
        result PARTIAL "$LABEL" "pod did not complete within 120s (phase: ${K_PHASE:-unknown})"
    fi
    exit 0
fi

MAP=$(kc logs "$POD" 2>/dev/null | awk '$1 == 0 { print $1, $2, $3; exit }')

if [ -z "$MAP" ]; then
    result UNKNOWN "$LABEL" "could not read uid_map from pod (phase: $K_PHASE)"
elif [ "$(printf '%s\n' "$MAP" | awk '{print $2}')" = "0" ]; then
    result INACTIVE "$LABEL" "hostUsers: false not honored - identity uid_map ($MAP)"
else
    result ACTIVE "$LABEL" "hostUsers: false remaps UID 0 - uid_map confirmed ($MAP)"
fi
