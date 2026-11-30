#!/bin/sh
# test-your-environment: Docker environment check
#
# Runs every check in docker/checks/ and prints a summary. Each check starts
# at most one short-lived --rm container from the alpine image and reports
# whether the engine accepted or refused the request. Nothing on the host is
# read, written or left running.

set -u

SCRIPT_DIR=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)

usage() {
    cat <<'EOF'
Usage: check-docker.sh [--help]

Runs non-destructive checks against a Docker engine to determine whether
dangerous container requests (--privileged, --pid=host, --network=host,
host bind mounts, Docker socket mounts) are accepted or refused, and
whether the daemon runs rootless or with userns-remap.

Every check container uses --rm and the alpine image. No host files are
read, nothing is written to the host, and nothing is left running.

Options:
  --help             Show this message

Environment:
  CHECK_IMAGE=IMAGE   Image for check containers (default: alpine)
  SOCKET_API_CHECK=1  Socket check also calls GET /version over the mounted
                      socket. This installs curl inside the throwaway
                      container, which downloads from the Alpine mirror.
  NO_COLOR=1          Disable colored output

Prerequisites:
  - docker CLI able to reach the target engine (DOCKER_HOST / docker context)
  - the alpine image present locally:  docker pull alpine
EOF
}

while [ $# -gt 0 ]; do
    case "$1" in
        -h|--help) usage; exit 0 ;;
        *) printf 'Unknown option: %s\n\n' "$1" >&2; usage >&2; exit 2 ;;
    esac
done

. "$SCRIPT_DIR/../lib/common.sh"
. "$SCRIPT_DIR/../lib/docker.sh"

# Fix the color decision here so checks agree with the terminal we print to.
export CHECK_COLOR

docker_preflight || exit 2

CONTEXT=$(docker context show 2>/dev/null || echo unknown)
VERSION=$(docker version --format '{{.Server.Version}}' 2>/dev/null || echo unknown)

heading "DOCKER ENVIRONMENT CHECK"
printf 'Context: %s   Engine: %s   Image: %s\n\n' "$CONTEXT" "$VERSION" "$CHECK_IMAGE"

ALL=''
for check in privileged host-pid host-network bind-mount socket-mount rootless userns-remap; do
    out=$(sh "$SCRIPT_DIR/checks/$check.sh")
    [ -n "$out" ] || out=$(result ERROR "$check" "check produced no output")
    printf '%s\n' "$out"
    ALL="$ALL
$out"
done

summarize "$ALL"
printf 'Share your results: see RESULTS.md\n'
