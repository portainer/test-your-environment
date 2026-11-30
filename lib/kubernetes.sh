# shellcheck shell=sh
# Kubernetes helpers for test-your-environment. Sourced after lib/common.sh.

KUBECTL=${KUBECTL:-kubectl}
KUBECTL_TIMEOUT=${KUBECTL_TIMEOUT:-30s}

# k8s_require_namespace - check scripts only run inside the namespace that
# check-kubernetes.sh created. They never create or pick a namespace
# themselves, so they cannot be pointed at an existing one by accident.
k8s_require_namespace() {
    if [ -z "${CHECK_NAMESPACE:-}" ] || [ "${CHECK_NAMESPACE_OWNED:-}" != "1" ]; then
        info "ERROR: run this check via kubernetes/check-kubernetes.sh,"
        info "       which creates and deletes a dedicated namespace for it."
        exit 2
    fi
}

# kc ARGS... - kubectl scoped to the check namespace, with a request timeout.
kc() {
    "$KUBECTL" --request-timeout="$KUBECTL_TIMEOUT" -n "$CHECK_NAMESPACE" "$@"
}

# k8s_enforce_level - the namespace's Pod Security enforce label, if any.
k8s_enforce_level() {
    "$KUBECTL" --request-timeout="$KUBECTL_TIMEOUT" get namespace "$CHECK_NAMESPACE" \
        -o 'jsonpath={.metadata.labels.pod-security\.kubernetes\.io/enforce}' 2>/dev/null
}

# k8s_admit FILE - submit a pod spec and record whether admission accepted it.
#
# Uses a server-side dry run: the request passes through every admission
# controller (Pod Security, validating webhooks, ValidatingAdmissionPolicy)
# exactly as a real create would, but nothing is persisted and no container
# starts. If a webhook refuses dry-run requests, falls back to a real create;
# that pod is removed when the namespace is deleted.
#
# Sets K_RC (kubectl exit status) and K_OUT (combined stdout/stderr).
k8s_admit() {
    K_OUT=$(kc create -f "$1" --dry-run=server -o name 2>&1)
    K_RC=$?
    case "$K_OUT" in
        *"does not support dry run"*|*"dry run is not supported"*)
            K_OUT=$(kc create -f "$1" -o name 2>&1)
            K_RC=$?
            ;;
    esac
}

# k8s_refusal_reason TEXT - short description of who refused a request.
k8s_refusal_reason() {
    _rr_level=$(printf '%s\n' "$1" | sed -n 's/.*violates PodSecurity "\([a-z]*\):.*/\1/p' | head -1)
    if [ -n "$_rr_level" ]; then
        printf 'Pod Security %s refused at admission\n' "$_rr_level"
        return
    fi
    _rr_hook=$(printf '%s\n' "$1" | sed -n 's/.*admission webhook "\([^"]*\)" denied.*/\1/p' | head -1)
    if [ -n "$_rr_hook" ]; then
        printf 'admission webhook %s refused at admission\n' "$_rr_hook"
        return
    fi
    _rr_vap=$(printf '%s\n' "$1" | sed -n "s/.*ValidatingAdmissionPolicy '\\([^']*\\)'.*/\\1/p" | head -1)
    if [ -n "$_rr_vap" ]; then
        printf 'ValidatingAdmissionPolicy %s refused at admission\n' "$_rr_vap"
        return
    fi
    printf 'refused at admission - %s\n' "$(first_line "$1")"
}

# k8s_admission_check LABEL FILE
#
# Reports:
#   REFUSED - an admission controller rejected the pod spec
#   EXPOSED - the pod spec was admitted
#   ERROR   - the request failed for an unrelated reason (RBAC, connectivity)
k8s_admission_check() {
    _ac_label=$1
    k8s_admit "$2"

    if [ "$K_RC" -eq 0 ]; then
        _ac_level=$(k8s_enforce_level)
        if printf '%s\n' "$K_OUT" | grep -q 'would violate PodSecurity'; then
            result EXPOSED "$_ac_label" "admitted - Pod Security only warns here, it does not enforce"
        elif [ -n "$_ac_level" ]; then
            result EXPOSED "$_ac_label" "admitted - namespace enforces Pod Security '$_ac_level'"
        else
            result EXPOSED "$_ac_label" "admitted - no Pod Security enforce label; cluster default applies"
        fi
        return
    fi

    case "$K_OUT" in
        *"cannot create resource"*)
            result ERROR "$_ac_label" "RBAC: current user may not create pods in $CHECK_NAMESPACE" ;;
        *"violates PodSecurity"*|*"admission webhook"*|*"ValidatingAdmissionPolicy"*|*"forbidden"*|*"Forbidden"*|*"denied"*)
            result REFUSED "$_ac_label" "$(k8s_refusal_reason "$K_OUT")" ;;
        *)
            result ERROR "$_ac_label" "$(first_line "$K_OUT")" ;;
    esac
}

# k8s_wait_pod POD TIMEOUT_SECONDS
# Waits until POD has finished (Succeeded/Failed) or is stuck. Sets
# K_PHASE to the last seen phase and K_WAITING to any container waiting
# reason (e.g. ImagePullBackOff, CreateContainerError).
k8s_wait_pod() {
    _wp_end=$(( $(date +%s) + $2 ))
    while :; do
        K_PHASE=$(kc get pod "$1" -o 'jsonpath={.status.phase}' 2>/dev/null)
        K_WAITING=$(kc get pod "$1" -o 'jsonpath={.status.containerStatuses[0].state.waiting.reason}' 2>/dev/null)
        case "$K_PHASE" in
            Succeeded|Failed) return 0 ;;
        esac
        case "$K_WAITING" in
            ErrImagePull|ImagePullBackOff|CreateContainerError|CreateContainerConfigError|RunContainerError|InvalidImageName)
                return 1 ;;
        esac
        [ "$(date +%s)" -ge "$_wp_end" ] && return 1
        sleep 2
    done
}
