# The smallest real use of the product: what ppctl renders for a team (Phase 004), written by hand.
# Provider and state for the local emulator come from a generated, gitignored zz_emulator.tf
# (scripts/tf-emulator.sh), so this file stays target-neutral.
module "invoices" {
  source = "../.."

  # platform-owned (ppctl sets these from platform/teams.yaml and the request's environment)
  team        = "payments"
  environment = "dev"
  cost_center = "CC-1001"

  # team-chosen (the request's inputs)
  name                      = "invoices"
  data_classification       = "confidential"
  expire_noncurrent_after_days = 30
}

output "bucket_name" { value = module.invoices.bucket_name }
output "kms_key_arn" { value = module.invoices.kms_key_arn }
output "read_policy_json" { value = module.invoices.read_policy_json }
