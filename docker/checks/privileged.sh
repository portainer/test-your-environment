#!/bin/sh
# Part of test-your-environment - non-destructive Docker checks.
# Safe to run against production: starts one short-lived --rm container,
# reads nothing from the host, writes nothing, leaves nothing behind.

CHECK_DIR=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
. "$CHECK_DIR/../../lib/common.sh"
. "$CHECK_DIR/../../lib/docker.sh"

docker_preflight || exit 2

# Does the engine accept --privileged?
docker_flag_check "--privileged" privileged-container-ran \
    --privileged -- sh -c "echo privileged-container-ran"
