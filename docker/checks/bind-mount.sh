#!/bin/sh
# Part of test-your-environment - non-destructive Docker checks.
# Safe to run against production: starts one short-lived --rm container,
# reads nothing from the host, writes nothing, leaves nothing behind.

CHECK_DIR=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
. "$CHECK_DIR/../../lib/common.sh"
. "$CHECK_DIR/../../lib/docker.sh"

docker_preflight || exit 2

# Does the engine accept a bind mount of a host path?
#
# The demo in the webinar used -v /:/host. This check deliberately mounts
# only /etc/hostname, read-only, and never reads it: it tests that the file
# appears at the mount point, which proves the mount was accepted.
#
# --mount is used rather than -v because --mount fails if the source does
# not exist, whereas -v would create an empty directory on the host.
docker_flag_check "Host bind mount" bindmount-ran \
    --mount type=bind,source=/etc/hostname,target=/host-hostname,readonly \
    -- sh -c "[ -f /host-hostname ] && echo bindmount-ran"
