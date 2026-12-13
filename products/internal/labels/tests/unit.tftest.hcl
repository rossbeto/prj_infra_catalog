# Unit tests for the naming and tagging standard. No provider, no network.
variables {
  team            = "payments"
  environment     = "dev"
  cost_center     = "CC-1001"
  name            = "invoices"
  product         = "s3-bucket"
  product_version = "1.0.0"
}

run "id_and_tags" {
  command = plan
  assert {
    condition     = output.id == "payments-dev-invoices"
    error_message = "id must be <team>-<environment>-<name>"
  }
  assert {
    condition = output.tags == {
      team                = "payments"
      environment         = "dev"
      cost-center         = "CC-1001"
      data-classification = "internal"
      managed-by          = "platform-products"
      product             = "s3-bucket"
      product-version     = "1.0.0"
    }
    error_message = "the 7 required tags, with data-classification defaulting to internal"
  }
  assert {
    condition     = output.is_prod == false
    error_message = "dev is not prod"
  }
}

run "prod_flag" {
  command = plan
  variables { environment = "prod" }
  assert {
    condition     = output.is_prod
    error_message = "prod must set is_prod"
  }
}

run "rejects_bad_team" {
  command = plan
  variables { team = "Payments!" }
  expect_failures = [var.team]
}

run "rejects_unknown_environment" {
  command = plan
  variables { environment = "staging" }
  expect_failures = [var.environment]
}

run "rejects_bad_cost_center" {
  command = plan
  variables { cost_center = "1001" }
  expect_failures = [var.cost_center]
}

run "rejects_bad_name" {
  command = plan
  variables { name = "x" }
  expect_failures = [var.name]
}

run "rejects_unknown_classification" {
  command = plan
  variables { data_classification = "secret" }
  expect_failures = [var.data_classification]
}

run "rejects_bad_version" {
  command = plan
  variables { product_version = "v1" }
  expect_failures = [var.product_version]
}
