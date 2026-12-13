# Platform-owned inputs: set by ppctl, never by the team (they are not in product.yaml `inputs`).
# Their validation lives in ../internal/labels (tested there).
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
  description = "Short name of the topic (validated in internal/labels)."
  type        = string
}

variable "data_classification" {
  description = "public | internal | confidential (validated in internal/labels)."
  type        = string
  default     = "internal"
}

variable "fifo" {
  description = "Create a FIFO topic. Changing it replaces the topic."
  type        = bool
  default     = false
}
