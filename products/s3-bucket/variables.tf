# Platform-owned inputs: set by ppctl, not the team (they are not in product.yaml `inputs`).
# Their validation lives in ../internal/labels.
variable "team" {
  description = "Owning team."
  type        = string
}

variable "environment" {
  description = "sandbox | dev | prod."
  type        = string
}

variable "cost_center" {
  description = "Cost centre of the team (CC-1234)."
  type        = string
}

variable "alarm_topic_arn" {
  description = "SNS topic that receives this product's alarms (optional)."
  type        = string
  default     = null
}

# Team-chosen inputs: exactly the `inputs` of product.yaml.
variable "name" {
  description = "Short name of the bucket (validated in internal/labels)."
  type        = string
}

variable "data_classification" {
  description = "public | internal | confidential (validated in internal/labels)."
  type        = string
  default     = "internal"
}

variable "versioning" {
  description = "Keep old object versions. Ignored (always on) in prod."
  type        = bool
  default     = true
}

variable "expire_noncurrent_after_days" {
  description = "Delete noncurrent object versions after this many days."
  type        = number
  default     = 90
  validation {
    condition     = var.expire_noncurrent_after_days >= 1 && var.expire_noncurrent_after_days <= 3650 && floor(var.expire_noncurrent_after_days) == var.expire_noncurrent_after_days
    error_message = "expire_noncurrent_after_days must be a whole number from 1 to 3650."
  }
}
