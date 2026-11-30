#!/bin/sh
# Part of test-your-environment - non-destructive Kubernetes checks.
# Runs only inside the dedicated namespace created by check-kubernetes.sh.

CHECK_DIR=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
MANIFESTS="$CHECK_DIR/../manifests"
. "$CHECK_DIR/../../lib/common.sh"
. "$CHECK_DIR/../../lib/kubernetes.sh"

k8s_require_namespace

# Are hostPID and hostNetwork refused at admission? Server-side dry runs.
k8s_admission_check "hostPID" "$MANIFESTS/test-hostpid.yaml"
k8s_admission_check "hostNetwork" "$MANIFESTS/test-hostnetwork.yaml"
