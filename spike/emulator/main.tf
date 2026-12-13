# simple-demo products, deploy to Floci.
# Run with `make spike`.
terraform {
  required_version = "~> 1.17"
  required_providers {
    aws = { source = "hashicorp/aws", version = "~> 6.0" }
  }
  backend "local" { path = "../../.emulator/spike.tfstate" }
}

variable "endpoint" {
  type    = string
  default = "http://127.0.0.1:16566"
}

variable "fifo" {
  description = "Flip to true on a second plan to see a replace (delete + create) in the plan JSON."
  type        = bool
  default     = false
}

provider "aws" {
  region                      = "eu-west-1"
  access_key                  = "test"
  secret_key                  = "test"
  skip_credentials_validation = true
  skip_metadata_api_check     = true
  s3_use_path_style           = true
  endpoints {
    s3         = var.endpoint
    sns        = var.endpoint
    kms        = var.endpoint
    cloudwatch = var.endpoint
    sts        = var.endpoint
    iam        = var.endpoint
  }
}

data "aws_caller_identity" "current" {}
data "aws_region" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  tags = {
    team                = "payments"
    environment         = "dev"
    cost-center         = "CC-1001"
    data-classification = "internal"
    managed-by          = "platform-products"
    product             = "spike"
    product-version     = "0.0.0"
  }
  bucket = "payments-dev-spike-${local.account_id}"
}

# 1. KMS key + alias, policy built with jsonencode
resource "aws_kms_key" "this" {
  description             = "spike key"
  enable_key_rotation     = true
  deletion_window_in_days = 7
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      { Sid = "AccountAdmin", Effect = "Allow", Principal = { AWS = "arn:aws:iam::${local.account_id}:root" },
      Action = "kms:*", Resource = "*" },
      { Sid = "CloudWatchAlarmsToEncryptedTopic", Effect = "Allow", Principal = { Service = "cloudwatch.amazonaws.com" },
      Action = ["kms:GenerateDataKey*", "kms:Decrypt"], Resource = "*" },
    ]
  })
  tags = local.tags
}

resource "aws_kms_alias" "this" {
  name          = "alias/payments-dev-spike"
  target_key_id = aws_kms_key.this.key_id
}

# 2. S3 bucket with every guardrail sub-resource
resource "aws_s3_bucket" "this" {
  bucket        = local.bucket
  force_destroy = true
  tags          = local.tags
}

resource "aws_s3_bucket_ownership_controls" "this" {
  bucket = aws_s3_bucket.this.id
  rule { object_ownership = "BucketOwnerEnforced" }
}

resource "aws_s3_bucket_public_access_block" "this" {
  bucket                  = aws_s3_bucket.this.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "this" {
  bucket = aws_s3_bucket.this.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = aws_kms_key.this.arn
    }
    bucket_key_enabled = true
  }
}

resource "aws_s3_bucket_versioning" "this" {
  bucket = aws_s3_bucket.this.id
  versioning_configuration { status = "Enabled" }
}

resource "aws_s3_bucket_lifecycle_configuration" "this" {
  bucket = aws_s3_bucket.this.id
  rule {
    id     = "expire-noncurrent"
    status = "Enabled"
    filter {}
    noncurrent_version_expiration { noncurrent_days = 90 }
  }
  depends_on = [aws_s3_bucket_versioning.this]
}

resource "aws_s3_bucket_policy" "this" {
  bucket = aws_s3_bucket.this.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "DenyInsecureTransport"
      Effect    = "Deny"
      Principal = "*"
      Action    = "s3:*"
      Resource  = [aws_s3_bucket.this.arn, "${aws_s3_bucket.this.arn}/*"]
      Condition = { Bool = { "aws:SecureTransport" = "false" } }
    }]
  })
  depends_on = [aws_s3_bucket_public_access_block.this]
}

# 3. Request metrics + 5xx alarm (prod opinion of s3-bucket)
resource "aws_s3_bucket_metric" "this" {
  bucket = aws_s3_bucket.this.id
  name   = "EntireBucket"
}

resource "aws_cloudwatch_metric_alarm" "s3_5xx" {
  alarm_name          = "payments-dev-spike-s3-5xx"
  namespace           = "AWS/S3"
  metric_name         = "5xxErrors"
  dimensions          = { BucketName = aws_s3_bucket.this.id, FilterId = "EntireBucket" }
  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 1
  threshold           = 0
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.this.arn]
  tags                = local.tags
}

# 4. SNS topic with KMS + topic policy (FIFO via var.fifo: changing it forces a replace)
resource "aws_sns_topic" "this" {
  name              = var.fifo ? "payments-dev-spike.fifo" : "payments-dev-spike"
  fifo_topic        = var.fifo
  kms_master_key_id = aws_kms_key.this.arn
  tags              = local.tags
}

resource "aws_sns_topic_policy" "this" {
  arn = aws_sns_topic.this.arn
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      { Sid = "AccountPublish", Effect = "Allow", Principal = { AWS = "arn:aws:iam::${local.account_id}:root" },
      Action = "sns:Publish", Resource = aws_sns_topic.this.arn },
      { Sid = "DenyInsecureTransport", Effect = "Deny", Principal = "*", Action = "sns:Publish",
      Resource = aws_sns_topic.this.arn, Condition = { Bool = { "aws:SecureTransport" = "false" } } },
    ]
  })
}

# 5. Delivery-failure alarm publishing to the (encrypted) topic
resource "aws_cloudwatch_metric_alarm" "sns_failed" {
  alarm_name          = "payments-dev-spike-sns-failed"
  namespace           = "AWS/SNS"
  metric_name         = "NumberOfNotificationsFailed"
  dimensions          = { TopicName = aws_sns_topic.this.name }
  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 1
  threshold           = 0
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.this.arn]
  tags                = local.tags
}

output "account_id" { value = local.account_id }
output "region" { value = data.aws_region.current.region }
output "bucket" { value = aws_s3_bucket.this.id }
output "topic_arn" { value = aws_sns_topic.this.arn }
output "kms_key_id" { value = aws_kms_key.this.key_id }
