#!/bin/sh
# Part of test-your-environment - non-destructive Kubernetes checks.
# Runs only inside the dedicated namespace created by check-kubernetes.sh.

CHECK_DIR=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
MANIFESTS="$CHECK_DIR/../manifests"
. "$CHECK_DIR/../../lib/common.sh"
. "$CHECK_DIR/../../lib/kubernetes.sh"

k8s_require_namespace

# What Pod Security level does the namespace get, and does it refuse a
# privileged container? Submitted as a server-side dry run: admission is
# evaluated, nothing is created.
k8s_admission_check "--privileged" "$MANIFESTS/test-privileged.yaml"
