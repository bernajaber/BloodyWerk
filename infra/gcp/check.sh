#!/usr/bin/env bash
# CI exercises only copied, non-secret inputs using mocked plans and no backend.
set -euo pipefail
umask 077
cd "$(dirname "$0")"
stage=$(mktemp -d "${TMPDIR:-/tmp}/bloodywerk-gcp.XXXXXXXX")
trap 'rm -rf -- "$stage"' EXIT
mkdir -p "$stage/module/tests" "$stage/home"
cp ./*.tf .terraform.lock.hcl "$stage/module/"
cp -R templates "$stage/module/"
cp tests/*.tftest.hcl "$stage/module/tests/"
cp terraform.tfvars.example "$stage/module/example.tfvars"
# The lockfile is checked in. Isolate provider caches and ignore local credentials.
export CHECKPOINT_DISABLE=1 TF_IN_AUTOMATION=1 HOME="$stage/home" TF_DATA_DIR="$stage/data"
unset TF_WORKSPACE TF_CLI_ARGS TF_CLI_ARGS_init TF_CLI_ARGS_test TF_CLI_ARGS_validate
terraform -chdir="$stage/module" fmt -check -recursive
terraform -chdir="$stage/module" init -backend=false -input=false -lockfile=readonly
terraform -chdir="$stage/module" validate
terraform -chdir="$stage/module" test

# Parse the expanded guest scripts without executing any bootstrap operation.
terraform -chdir="$stage/module" test -verbose -json \
  -filter=tests/security.tftest.hcl -filter=tests/storage.tftest.hcl |
  jq -r 'select(.type == "test_plan") | .test_plan.resource_changes[]? |
    select(.type == "google_compute_instance") | .change.after.metadata_startup_script' > "$stage/startup"
grep -q '^BW_READY$' "$stage/startup"
grep -q '^BW_REFRESH$' "$stage/startup"
bash -n "$stage/startup"
awk '
  /^cat > (prepare|server|ready|refresh) <<.BW_/ { body = 1; next }
  /^BW_(PREPARE|SERVER|READY|REFRESH)$/ { body = 0; next }
  body { print }
' "$stage/startup" > "$stage/guest"
test -s "$stage/guest"
bash -n "$stage/guest"

# Check the dormant Cloud Run example against the same provider schema and
# confirm it still refuses a deployment even if copied to a .tf file.
cp cloud-run.tf.example "$stage/module/cloud-run.tf"
cp tests/reference/guard.tftest.hcl.example "$stage/module/tests/guard.tftest.hcl"
terraform -chdir="$stage/module" fmt -check -recursive
terraform -chdir="$stage/module" validate
terraform -chdir="$stage/module" test -filter=tests/guard.tftest.hcl
