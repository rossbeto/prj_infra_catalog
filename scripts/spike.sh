#!/usr/bin/env bash
#   1 simple s3 and sns resoureces                   
#   2 read each guardrail back with the aws CLI
#   3 plan again: no drift                           
#   4 a fifo flip shows up as a replace (delete+create)
#   5 a 12-digit access key = an isolated account    
#   6 destroy
# Uses the host terraform (TF_LOCAL=1) because it talks to Floci on 127.0.0.1. Prints one PASS/FAIL line per check.
set -uo pipefail
cd "$(dirname "$0")/.."
scripts/emu.sh assert-local >/dev/null || exit 1
export TF_PLUGIN_CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/aws-platform-products/terraform-plugins"
mkdir -p "$TF_PLUGIN_CACHE_DIR" .emulator
tf() { terraform -chdir=spike/emulator "$@" -input=false -no-color; }      # init/plan/apply/destroy
tfr() { terraform -chdir=spike/emulator "$@"; }                              # state/output/show (no -input flag)
fails=0
check() {  # check <name> <expected> <actual>
  if [ "$2" = "$3" ]; then printf 'PASS  %-34s %s\n' "$1" "$3"; else printf 'FAIL  %-34s expected [%s] got [%s]\n' "$1" "$2" "$3"; fails=$((fails + 1)); fi
}

tf init >/dev/null || exit 1
start=$(date +%s)
tf apply -auto-approve >.emulator/spike-apply.log 2>&1
check "apply" "0" "$?"
check "resources in state" "14" "$(tfr state list | grep -vc '^data\.')"
echo "      apply took $(( $(date +%s) - start )) s (lifecycle configuration alone ~55 s on Floci)"

aws_() { ( . <(scripts/aws-env.sh) && aws "$@" --output text 2>&1 ); }
b=$(tfr output -raw bucket); t=$(tfr output -raw topic_arn); k=$(tfr output -raw kms_key_id)
check "s3 sse algorithm" "aws:kms" "$(aws_ s3api get-bucket-encryption --bucket "$b" --query 'ServerSideEncryptionConfiguration.Rules[0].ApplyServerSideEncryptionByDefault.SSEAlgorithm')"
check "s3 bucket key" "True" "$(aws_ s3api get-bucket-encryption --bucket "$b" --query 'ServerSideEncryptionConfiguration.Rules[0].BucketKeyEnabled')"
check "s3 public access block (4 x true)" "True	True	True	True" "$(aws_ s3api get-public-access-block --bucket "$b" --query 'PublicAccessBlockConfiguration.[BlockPublicAcls,IgnorePublicAcls,BlockPublicPolicy,RestrictPublicBuckets]')"
check "s3 ownership" "BucketOwnerEnforced" "$(aws_ s3api get-bucket-ownership-controls --bucket "$b" --query 'OwnershipControls.Rules[0].ObjectOwnership')"
check "s3 versioning" "Enabled" "$(aws_ s3api get-bucket-versioning --bucket "$b" --query Status)"
check "s3 tags" "7" "$(aws_ s3api get-bucket-tagging --bucket "$b" --query 'length(TagSet)')"
check "s3 policy denies non-TLS" "1" "$(aws_ s3api get-bucket-policy --bucket "$b" --query Policy | grep -c '"aws:SecureTransport":"false"')"
check "s3 lifecycle rule" "expire-noncurrent" "$(aws_ s3api get-bucket-lifecycle-configuration --bucket "$b" --query 'Rules[0].ID')"
check "s3 request metrics" "EntireBucket" "$(aws_ s3api get-bucket-metrics-configuration --bucket "$b" --id EntireBucket --query MetricsConfiguration.Id)"
check "sns kms key set" "1" "$(aws_ sns get-topic-attributes --topic-arn "$t" --query Attributes.KmsMasterKeyId | grep -c "key/$k")"
check "sns tags" "7" "$(aws_ sns list-tags-for-resource --resource-arn "$t" --query 'length(Tags)')"
check "kms rotation" "True" "$(aws_ kms get-key-rotation-status --key-id "$k" --query KeyRotationEnabled)"
check "kms tags" "7" "$(aws_ kms list-resource-tags --key-id "$k" --query 'length(Tags)')"
check "cloudwatch alarms -> topic" "2" "$(aws_ cloudwatch describe-alarms --query "length(MetricAlarms[?AlarmActions[0]=='$t'])")"

tf plan -detailed-exitcode >/dev/null 2>&1
check "second plan: no drift" "0" "$?"

tf plan -var fifo=true -out=../../.emulator/fifo.tfplan >/dev/null 2>&1
check "fifo flip = replace of the topic" "delete,create" "$(tfr show -json ../../.emulator/fifo.tfplan | python3 -c '
import json, sys
plan = json.load(sys.stdin)
print(",".join(next(r["change"]["actions"] for r in plan["resource_changes"] if r["address"] == "aws_sns_topic.this")))')"

acct() { ( . <(scripts/aws-env.sh eu-west-1 "$1") && aws sts get-caller-identity --query Account --output text ); }
check "access key 111111111111 = account" "111111111111" "$(acct 111111111111)"
check "access key 222222222222 = account" "222222222222" "$(acct 222222222222)"
check "accounts isolated (no topics in 111..)" "0" "$( ( . <(scripts/aws-env.sh eu-west-1 111111111111) && aws sns list-topics --query 'length(Topics)' --output text ) )"

tf destroy -auto-approve >.emulator/spike-destroy.log 2>&1
check "destroy" "0" "$?"
echo "spike: $fails failure(s)"
[ "$fails" = 0 ]
