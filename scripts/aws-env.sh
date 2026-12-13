#!/usr/bin/env bash
# Print the AWS environment for the local emulator; use it in a subshell:   ( . <(scripts/aws-env.sh) && aws ... )
# Real-credential variables are always unset first, so a local run can never reach a real account by accident.
#   scripts/aws-env.sh [region] [access-key]     (access key defaults to `test`; the spike also tries 12-digit keys)
set -euo pipefail
region=${1:-${AWS_REGION:-us-east-1}}
key=${2:-test}
cat <<ENV
unset AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN AWS_PROFILE AWS_DEFAULT_PROFILE \\
  AWS_WEB_IDENTITY_TOKEN_FILE AWS_ROLE_ARN AWS_ROLE_SESSION_NAME AWS_CONTAINER_CREDENTIALS_RELATIVE_URI \\
  AWS_CONTAINER_CREDENTIALS_FULL_URI AWS_CONTAINER_AUTHORIZATION_TOKEN AWS_CA_BUNDLE \\
  AWS_SHARED_CREDENTIALS_FILE AWS_CONFIG_FILE AWS_ENDPOINT_URL
export AWS_REGION=$region AWS_DEFAULT_REGION=$region AWS_EC2_METADATA_DISABLED=true AWS_PAGER=""
export AWS_ENDPOINT_URL=http://127.0.0.1:16566 AWS_ACCESS_KEY_ID=$key AWS_SECRET_ACCESS_KEY=test
ENV
