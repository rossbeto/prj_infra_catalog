# The naming and tagging standard of the platform, in one place: every product calls this module.
# Changing the standard (a new required tag, a new name format) is a change here, released as a new
# product minor version, not an edit in every product.
locals {
  id = "${var.team}-${var.environment}-${var.name}"

  # The 7 required tags. Policy P-001 checks the same keys on every plan.
  tags = {
    team                = var.team
    environment         = var.environment
    cost-center         = var.cost_center
    data-classification = var.data_classification
    managed-by          = "platform-products"
    product             = var.product
    product-version     = var.product_version
  }
}
