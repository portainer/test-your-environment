#!/bin/sh
# Part of test-your-environment - non-destructive Kubernetes checks.
# Runs only inside the dedicated namespace created by check-kubernetes.sh.

CHECK_DIR=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
MANIFESTS="$CHECK_DIR/../manifests"
. "$CHECK_DIR/../../lib/common.sh"
. "$CHECK_DIR/../../lib/kubernetes.sh"

k8s_require_namespace

# Are hostPath volumes refused at admission? Server-side dry run of a pod
# that would mount only /etc/hostname read-only.
k8s_admission_check "hostPath volumes" "$MANIFESTS/test-hostpath.yaml"
