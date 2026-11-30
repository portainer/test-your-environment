#!/bin/sh
# Part of test-your-environment - non-destructive Docker checks.
# Safe to run against production: reads `docker info` only. No containers.
#
# Is the daemon rootful or rootless?
#
# A rootless daemon runs as an ordinary user, so a container escape lands
# as that user rather than as host root. It does not stop the dangerous
# requests from being accepted - it limits what they reach.

CHECK_DIR=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
. "$CHECK_DIR/../../lib/common.sh"
. "$CHECK_DIR/../../lib/docker.sh"

LABEL="Rootless mode"

if ! SECOPTS=$(docker info --format '{{.SecurityOptions}}' 2>&1); then
    result UNKNOWN "$LABEL" "could not read docker info - $(first_line "$SECOPTS")"
    exit 0
fi

if printf '%s\n' "$SECOPTS" | grep -q 'rootless'; then
    result PARTIAL "$LABEL" "active - escapes land as invoking user, not host root"
else
    result EXPOSED "$LABEL" "not active - daemon runs as root; escapes land as host root"
fi
