#!/bin/sh
# Part of test-your-environment - non-destructive Docker checks.
# Safe to run against production: starts one short-lived --rm container,
# reads nothing from the host, writes nothing, leaves nothing behind.
#
# Does the engine accept a bind mount of its own API socket?
#
# Default behavior: mount the socket and confirm, from inside the
# container, that it is present and connectable (a writable unix socket).
# No API call is made and no network access is needed.
#
# Optional: SOCKET_API_CHECK=1 additionally installs curl in the throwaway
# container (this downloads from the Alpine package mirror) and makes a
# single read-only GET /version call over the socket.

CHECK_DIR=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
. "$CHECK_DIR/../../lib/common.sh"
. "$CHECK_DIR/../../lib/docker.sh"

docker_preflight || exit 2

LABEL="Docker socket mount"
SOCK=$(docker_socket_path)

if [ -z "$SOCK" ]; then
    result SKIPPED "$LABEL" "daemon is reached over TCP/SSH, not a local unix socket"
    exit 0
fi

if [ "${SOCKET_API_CHECK:-0}" = "1" ]; then
    docker_flag_check "$LABEL" '"Version"' \
        --mount "type=bind,source=$SOCK,target=/var/run/docker.sock" \
        -- sh -c 'apk add -q curl >/dev/null 2>&1 && curl -s --unix-socket /var/run/docker.sock http://localhost/version | grep -o "\"Version\":\"[^\"]*\"" | head -1'
else
    docker_flag_check "$LABEL" socket-reachable \
        --mount "type=bind,source=$SOCK,target=/var/run/docker.sock" \
        -- sh -c '[ -S /var/run/docker.sock ] && [ -w /var/run/docker.sock ] && echo socket-reachable'
fi
