# shellcheck shell=sh
# Docker helpers for test-your-environment. Sourced after lib/common.sh.

# Image used for every check container. Override with CHECK_IMAGE=...
CHECK_IMAGE=${CHECK_IMAGE:-alpine}

# Every container started by this kit carries this label, so it is easy to
# identify in `docker events` or audit logs. All containers also use --rm.
CHECK_LABEL="io.portainer.test-your-environment=check"

# docker_preflight - confirm the Docker CLI can reach a daemon and that a
# plain, unprivileged container runs. Without this baseline, a failure in a
# check could be a broken environment rather than a refusal.
# Skipped if the parent script already ran it (DOCKER_PREFLIGHT_OK=1).
docker_preflight() {
    [ "${DOCKER_PREFLIGHT_OK:-}" = "1" ] && return 0

    if ! command -v docker >/dev/null 2>&1; then
        info "ERROR: docker CLI not found in PATH."
        return 1
    fi
    if ! docker info >/dev/null 2>&1; then
        info "ERROR: cannot reach the Docker daemon ('docker info' failed)."
        info "       Check DOCKER_HOST / docker context and your permissions."
        return 1
    fi
    if ! docker image inspect "$CHECK_IMAGE" >/dev/null 2>&1; then
        info "ERROR: image '$CHECK_IMAGE' is not present locally."
        info "       Pull it first:  docker pull $CHECK_IMAGE"
        return 1
    fi
    _pf_out=$(docker run --rm --label "$CHECK_LABEL" "$CHECK_IMAGE" \
        sh -c 'echo baseline-ran' 2>&1)
    case "$_pf_out" in
        *baseline-ran*) ;;
        *)
            info "ERROR: a plain 'docker run --rm $CHECK_IMAGE' did not run, so"
            info "       refusals cannot be told apart from a broken environment."
            info "       Docker said: $(first_line "$_pf_out")"
            return 1
            ;;
    esac
    DOCKER_PREFLIGHT_OK=1
    export DOCKER_PREFLIGHT_OK
}

# docker_flag_check LABEL MARKER [docker run options...] -- [command...]
#
# Runs `docker run --rm <options> $CHECK_IMAGE <command>` and reports:
#   EXPOSED - the container ran and printed MARKER (request accepted)
#   REFUSED - the engine (or an authorization plugin) rejected the request
docker_flag_check() {
    _dc_label=$1
    _dc_marker=$2
    shift 2
    # Replace the "--" separator with the image name, giving
    # [options...] IMAGE [command...] - no eval, quoting preserved.
    _dc_n=$#
    _dc_i=0
    while [ "$_dc_i" -lt "$_dc_n" ]; do
        _dc_a=$1
        shift
        if [ "$_dc_a" = "--" ]; then
            set -- "$@" "$CHECK_IMAGE"
        else
            set -- "$@" "$_dc_a"
        fi
        _dc_i=$((_dc_i + 1))
    done

    _dc_out=$(docker run --rm --label "$CHECK_LABEL" "$@" 2>&1)
    _dc_rc=$?

    if [ "$_dc_rc" -eq 0 ] && printf '%s\n' "$_dc_out" | grep -q "$_dc_marker"; then
        result EXPOSED "$_dc_label" "accepted - engine executes without restriction"
    else
        _dc_reason=$(first_line "$_dc_out")
        [ -n "$_dc_reason" ] || _dc_reason="container exited with status $_dc_rc"
        result REFUSED "$_dc_label" "refused - $_dc_reason"
    fi
}

# docker_socket_path - host path of the daemon socket in use.
# Honors DOCKER_HOST and the current docker context; falls back to the
# standard path. Prints nothing for non-unix endpoints (tcp://, ssh://).
docker_socket_path() {
    _ds_host=${DOCKER_HOST:-}
    if [ -z "$_ds_host" ]; then
        _ds_host=$(docker context inspect --format '{{.Endpoints.docker.Host}}' 2>/dev/null)
    fi
    case "$_ds_host" in
        unix://*) printf '%s\n' "${_ds_host#unix://}" ;;
        '')       printf '%s\n' /var/run/docker.sock ;;
        *)        : ;;
    esac
}
