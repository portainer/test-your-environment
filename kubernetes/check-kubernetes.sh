#!/bin/sh
# test-your-environment: Kubernetes environment check
#
# Creates a dedicated namespace, runs every check in kubernetes/checks/
# inside it, prints a summary, and deletes the namespace on exit - whether
# the checks pass, fail, or the script is interrupted.

set -u

SCRIPT_DIR=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)

usage() {
    cat <<'EOF'
Usage: check-kubernetes.sh [--namespace NAME]

Runs non-destructive checks against a Kubernetes cluster to determine
whether dangerous pod requests are refused at admission.

Options:
  --namespace NAME   Namespace to use for checks (default: escape-checks)
                     The namespace is created at the start and deleted on exit.
                     WARNING: do not point this at an existing production namespace.
                     The script will delete it on completion.
  --help             Show this message

If you supply a custom namespace, it will be created and deleted by this
script. Do not point this at an existing production namespace. As a
safeguard, the script refuses to run if the namespace already exists.

Prerequisites:
  - kubectl configured and pointing at the target cluster
  - Sufficient RBAC to create/delete namespaces and pods
    (the NetworkPolicy check also needs services, networkpolicies and pods/exec)
  - Nodes able to pull the alpine and busybox images
EOF
}

NAMESPACE=escape-checks

while [ $# -gt 0 ]; do
    case "$1" in
        -h|--help) usage; exit 0 ;;
        --namespace)
            [ $# -ge 2 ] || { printf 'ERROR: --namespace needs a value\n' >&2; exit 2; }
            NAMESPACE=$2; shift 2 ;;
        --namespace=*) NAMESPACE=${1#--namespace=}; shift ;;
        *) printf 'Unknown option: %s\n\n' "$1" >&2; usage >&2; exit 2 ;;
    esac
done

. "$SCRIPT_DIR/../lib/common.sh"
. "$SCRIPT_DIR/../lib/kubernetes.sh"
export CHECK_COLOR

# --- Safety checks on the namespace name ------------------------------------

if ! printf '%s\n' "$NAMESPACE" | grep -Eq '^[a-z0-9]([-a-z0-9]{0,61}[a-z0-9])?$'; then
    info "ERROR: '$NAMESPACE' is not a valid namespace name."
    exit 2
fi
case "$NAMESPACE" in
    default|kube-system|kube-public|kube-node-lease|portainer)
        info "ERROR: refusing to use the '$NAMESPACE' namespace. Pick a new, unused name."
        exit 2 ;;
esac

# --- Cluster preflight ------------------------------------------------------

if ! command -v "$KUBECTL" >/dev/null 2>&1; then
    info "ERROR: kubectl not found in PATH."
    exit 2
fi

CONTEXT=$("$KUBECTL" config current-context 2>/dev/null || echo unknown)
if ! "$KUBECTL" --request-timeout="$KUBECTL_TIMEOUT" get --raw /version >/dev/null 2>&1; then
    info "ERROR: cannot reach the cluster for context '$CONTEXT'."
    exit 2
fi
SERVER_VERSION=$("$KUBECTL" --request-timeout="$KUBECTL_TIMEOUT" get --raw /version 2>/dev/null \
    | sed -n 's/.*"gitVersion"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -1)

for verb in create delete; do
    if [ "$("$KUBECTL" --request-timeout="$KUBECTL_TIMEOUT" auth can-i "$verb" namespaces 2>/dev/null)" != "yes" ]; then
        info "ERROR: current user may not $verb namespaces (kubectl auth can-i $verb namespaces)."
        exit 2
    fi
done

# Never adopt - and therefore never delete - a namespace we did not create.
if "$KUBECTL" --request-timeout="$KUBECTL_TIMEOUT" get namespace "$NAMESPACE" >/dev/null 2>&1; then
    info "ERROR: namespace '$NAMESPACE' already exists."
    info "       This script only uses a namespace it creates itself, and deletes it"
    info "       afterwards, so it will not touch an existing one. If this is left over"
    info "       from an earlier interrupted run, delete it and re-run:"
    info "         kubectl delete namespace $NAMESPACE"
    exit 2
fi

# --- Namespace lifecycle ----------------------------------------------------

CREATED=0
cleanup() {
    trap - EXIT INT TERM
    if [ "$CREATED" = "1" ]; then
        info ""
        info "Cleaning up: deleting namespace '$NAMESPACE'..."
        if ! "$KUBECTL" delete namespace "$NAMESPACE" --ignore-not-found --wait=true --timeout=120s >/dev/null 2>&1; then
            info "WARNING: namespace deletion did not finish within 120s."
            info "         Check with: kubectl get namespace $NAMESPACE"
        fi
    fi
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

info "Cluster context: $CONTEXT"
info "Creating namespace '$NAMESPACE'..."
if ! OUT=$("$KUBECTL" --request-timeout="$KUBECTL_TIMEOUT" create namespace "$NAMESPACE" 2>&1); then
    info "ERROR: could not create namespace '$NAMESPACE': $(first_line "$OUT")"
    exit 2
fi
CREATED=1
"$KUBECTL" --request-timeout="$KUBECTL_TIMEOUT" label namespace "$NAMESPACE" \
    app.kubernetes.io/managed-by=test-your-environment >/dev/null 2>&1 || :

# Pods cannot be admitted until the namespace's default ServiceAccount exists.
i=0
until "$KUBECTL" --request-timeout="$KUBECTL_TIMEOUT" -n "$NAMESPACE" get serviceaccount default >/dev/null 2>&1; do
    i=$((i + 1))
    if [ "$i" -ge 30 ]; then
        info "ERROR: default ServiceAccount did not appear in '$NAMESPACE'."
        exit 2
    fi
    sleep 1
done

CHECK_NAMESPACE=$NAMESPACE
CHECK_NAMESPACE_OWNED=1
export CHECK_NAMESPACE CHECK_NAMESPACE_OWNED

ns_label() {
    "$KUBECTL" --request-timeout="$KUBECTL_TIMEOUT" get namespace "$NAMESPACE" \
        -o "jsonpath={.metadata.labels.pod-security\\.kubernetes\\.io/$1}" 2>/dev/null
}
PSS_ENFORCE=$(ns_label enforce)
PSS_WARN=$(ns_label warn)
PSS_AUDIT=$(ns_label audit)

info "Running checks (the NetworkPolicy check can take a minute)..."
info ""

heading "KUBERNETES ENVIRONMENT CHECK  (namespace: $NAMESPACE)"
printf 'Context: %s   Server: %s\n' "$CONTEXT" "${SERVER_VERSION:-unknown}"
printf 'Pod Security labels on new namespace: enforce=%s warn=%s audit=%s\n\n' \
    "${PSS_ENFORCE:-<none - cluster default>}" "${PSS_WARN:-<none>}" "${PSS_AUDIT:-<none>}"

ALL=''
for check in pod-security hostpath host-namespaces user-namespaces network-policy; do
    out=$(sh "$SCRIPT_DIR/checks/$check.sh")
    [ -n "$out" ] || out=$(result ERROR "$check" "check produced no output")
    printf '%s\n' "$out"
    ALL="$ALL
$out"
done

summarize "$ALL"
printf 'Share your results: see RESULTS.md\n'
