#!/usr/bin/env bash
# Run Terraform, tflint or conftest from pinned container images: nothing installed on the host, no sudo.
# TF_LOCAL=1 uses the host `terraform` binary instead of the image (ppctl uses the host binary).
#   scripts/tf.sh terraform <args>    scripts/tf.sh tflint <args>    scripts/tf.sh conftest <args>
# Extra `docker run` options can be passed in TF_DOCKER_OPTS (e.g. --network host to reach the emulator).
set -euo pipefail
cd "$(dirname "$0")/.."
TERRAFORM_IMAGE=hashicorp/terraform:1.17.3
TFLINT_IMAGE=ghcr.io/terraform-linters/tflint:v0.66.0
CONFTEST_IMAGE=openpolicyagent/conftest:v0.62.0
tool=${1:?terraform|tflint|conftest}; shift
cache="${XDG_CACHE_HOME:-$HOME/.cache}/aws-platform-products"
mkdir -p "$cache/terraform-plugins" "$cache/tflint"
# shellcheck disable=SC2206
extra=(${TF_DOCKER_OPTS:-})
run() {
  docker run --rm -u "$(id -u):$(id -g)" -e HOME=/tmp -v "$PWD:/work" -w /work "${extra[@]}" "$@"
}
case "$tool" in
  terraform)
    if [ "${TF_LOCAL:-0}" = 1 ]; then
      want=${TERRAFORM_IMAGE##*:}
      have=$(terraform version -json | python3 -c 'import json,sys; print(json.load(sys.stdin)["terraform_version"])')
      [ "$have" = "$want" ] || echo "warning: host terraform $have differs from the pinned $want" >&2
      TF_PLUGIN_CACHE_DIR="$cache/terraform-plugins" exec terraform "$@"
    fi
    run -e TF_IN_AUTOMATION=1 -e TF_PLUGIN_CACHE_DIR=/cache/plugins -e TF_PLUGIN_CACHE_MAY_BREAK_DEPENDENCY_LOCK_FILE=1 \
      -v "$cache/terraform-plugins:/cache/plugins" "$TERRAFORM_IMAGE" "$@" ;;
  tflint)
    run -v "$cache/tflint:/tmp/.tflint.d" "$TFLINT_IMAGE" "$@" ;;
  conftest)
    run "$CONFTEST_IMAGE" "$@" ;;
  *) echo "unknown tool $tool (terraform | tflint | conftest)" >&2; exit 2 ;;
esac
