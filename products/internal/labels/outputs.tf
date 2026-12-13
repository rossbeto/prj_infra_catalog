output "id" {
  description = "Resource name prefix: <team>-<environment>-<name>."
  value       = local.id
}

output "tags" {
  description = "The 7 required tags."
  value       = local.tags
}

output "is_prod" {
  description = "True in the prod environment, where products apply stricter opinions."
  value       = var.environment == "prod"
}
