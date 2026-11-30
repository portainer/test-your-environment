#!/bin/sh
# Part of test-your-environment - non-destructive Docker checks.
# Safe to run against production: reads `docker info` only. No containers.
#
# Is userns-remap enabled on the daemon?
#
# With userns-remap, root inside a container is mapped to an unprivileged
# subordinate UID on the host, so UID 0 in the container is not UID 0 on
# the host.

CHECK_DIR=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
. "$CHECK_DIR/../../lib/common.sh"
. "$CHECK_DIR/../../lib/docker.sh"

LABEL="userns-remap"

if ! SECOPTS=$(docker info --format '{{.SecurityOptions}}' 2>&1); then
    result UNKNOWN "$LABEL" "could not read docker info - $(first_line "$SECOPTS")"
    exit 0
fi

if printf '%s\n' "$SECOPTS" | grep -q 'name=userns'; then
    result ACTIVE "$LABEL" "enabled - container UID 0 is remapped on the host"
else
    result EXPOSED "$LABEL" "not enabled"
fi
