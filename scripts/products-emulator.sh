#!/usr/bin/env bash
# Apply every product's examples/basic to Floci, read the guardrails back with the aws CLI, plan again (no drift),
# then destroy.
set -uo pipefail
cd "$(dirname "$0")/.."
fails=0
check() {
  if [ "$2" = "$3" ]; then printf 'PASS  %-38s %s\n' "$1" "$3"; else printf 'FAIL  %-38s expected [%s] got [%s]\n' "$1" "$2" "$3"; fails=$((fails + 1)); fi
}
aws_() { ( . <(scripts/aws-env.sh) && aws "$@" --output text 2>&1 ); }
tfe() { scripts/tf-emulator.sh "$@"; }

for root in products/s3-bucket/examples/basic products/sns-topic/examples/basic; do
  echo "== $root"
  start=$(date +%s)
  tfe "$root" apply -auto-approve -input=false -no-color >".emulator/apply.log" 2>&1
  check "apply" "0" "$?"
  echo "      took $(( $(date +%s) - start )) s"
  case "$root" in
    products/s3-bucket/*)
      b=$(tfe "$root" output -raw bucket_name)
      check "bucket name" "payments-dev-invoices-000000000000" "$b"
      check "sse aws:kms + bucket key" "aws:kms	True" "$(aws_ s3api get-bucket-encryption --bucket "$b" --query 'ServerSideEncryptionConfiguration.Rules[0].[ApplyServerSideEncryptionByDefault.SSEAlgorithm,BucketKeyEnabled]')"
      check "public access block 4 x true" "True	True	True	True" "$(aws_ s3api get-public-access-block --bucket "$b" --query 'PublicAccessBlockConfiguration.[BlockPublicAcls,IgnorePublicAcls,BlockPublicPolicy,RestrictPublicBuckets]')"
      check "versioning" "Enabled" "$(aws_ s3api get-bucket-versioning --bucket "$b" --query Status)"
      check "noncurrent expiry days" "30" "$(aws_ s3api get-bucket-lifecycle-configuration --bucket "$b" --query 'Rules[0].NoncurrentVersionExpiration.NoncurrentDays')"
      check "tag data-classification" "confidential" "$(aws_ s3api get-bucket-tagging --bucket "$b" --query "TagSet[?Key=='data-classification'].Value")"
      check "tag product-version" "1.0.0" "$(aws_ s3api get-bucket-tagging --bucket "$b" --query "TagSet[?Key=='product-version'].Value")"
      ;;
    products/sns-topic/*)
      t=$(tfe "$root" output -raw topic_arn)
      check "topic arn" "arn:aws:sns:eu-west-1:000000000000:payments-dev-order-events" "$t"
      check "topic kms key = product key" "$(tfe "$root" output -raw kms_key_arn)" "$(aws_ sns get-topic-attributes --topic-arn "$t" --query Attributes.KmsMasterKeyId)"
      check "topic tags" "7" "$(aws_ sns list-tags-for-resource --resource-arn "$t" --query 'length(Tags)')"
      check "delivery-failure alarm" "NumberOfNotificationsFailed" "$(aws_ cloudwatch describe-alarms --alarm-names payments-dev-order-events-delivery-failures --query 'MetricAlarms[0].MetricName')"
      ;;
  esac
  tfe "$root" plan -detailed-exitcode -input=false -no-color >/dev/null 2>&1
  check "second plan: no drift" "0" "$?"
  tfe "$root" destroy -auto-approve -input=false -no-color >".emulator/destroy.log" 2>&1
  check "destroy" "0" "$?"
done
echo "products-emulator: $fails failure(s)"
[ "$fails" = 0 ]
