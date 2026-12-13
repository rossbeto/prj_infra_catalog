variable "team" {
  description = "Owning team (platform-owned input, set by ppctl from platform/teams.yaml)."
  type        = string
  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,15}$", var.team))
    error_message = "team must be 2-16 characters: lowercase letters, digits and '-', starting with a letter."
  }
}

variable "environment" {
  description = "sandbox | dev | prod (platform-owned input)."
  type        = string
  validation {
    condition     = contains(["sandbox", "dev", "prod"], var.environment)
    error_message = "environment must be one of: sandbox, dev, prod."
  }
}

variable "cost_center" {
  description = "Cost centre of the team, format CC-1234 (platform-owned input)."
  type        = string
  validation {
    condition     = can(regex("^CC-[0-9]{4}$", var.cost_center))
    error_message = "cost_center must look like CC-1234."
  }
}

variable "name" {
  description = "Short name of the instance, chosen by the team."
  type        = string
  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{2,20}$", var.name))
    error_message = "name must be 3-21 characters: lowercase letters, digits and '-', starting with a letter."
  }
}

variable "data_classification" {
  description = "public | internal | confidential."
  type        = string
  default     = "internal"
  validation {
    condition     = contains(["public", "internal", "confidential"], var.data_classification)
    error_message = "data_classification must be one of: public, internal, confidential."
  }
}

variable "product" {
  description = "Catalog product name, e.g. s3-bucket."
  type        = string
}

variable "product_version" {
  description = "Semantic version of the product module (platform-owned input)."
  type        = string
  validation {
    condition     = can(regex("^[0-9]+\\.[0-9]+\\.[0-9]+$", var.product_version))
    error_message = "product_version must be a semantic version like 1.0.0."
  }
}
