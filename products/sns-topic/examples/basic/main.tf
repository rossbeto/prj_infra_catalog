# The smallest real use of the product.
# Provider and state for the local emulator come from a generated, gitignored zz_emulator.tf
# (scripts/tf-emulator.sh), so this file stays target-neutral.
module "order_events" {
  source = "../.."

  # platform-owned
  team        = "payments"
  environment = "dev"
  cost_center = "CC-1001"

  # team-chosen
  name = "order-events"
}

output "topic_arn" { value = module.order_events.topic_arn }
output "kms_key_arn" { value = module.order_events.kms_key_arn }
output "publish_policy_json" { value = module.order_events.publish_policy_json }
