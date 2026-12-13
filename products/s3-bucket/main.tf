# s3-bucket: a private, encrypted bucket. Encryption, public access, TLS, naming and tags are enforced by organization standards

locals {
  manifest = yamldecode(file("${path.module}/product.yaml"))
}

module "labels" {
  source              = "../internal/labels"
  team                = var.team
  environment         = var.environment
  cost_center         = var.cost_center
  name                = var.name
  data_classification = var.data_classification
  product             = local.manifest.name
  product_version     = local.manifest.version
}

data "aws_caller_identity" "current" {}

locals {
  is_prod    = module.labels.is_prod
  tags       = module.labels.tags
  account_id = data.aws_caller_identity.current.account_id
  # Global namespace: the account id makes the name unique. Longest case: 16 (team) + 7 (sandbox) +
  # 21 (name) + 3 dashes + 13 = 60 characters, within S3's 63, so no length check is needed.
  bucket_name = "${module.labels.id}-${local.account_id}"
  versioning  = var.versioning || local.is_prod
}

resource "aws_kms_key" "this" {
  description             = "s3-bucket ${local.bucket_name}"
  enable_key_rotation     = true
  deletion_window_in_days = local.is_prod ? 30 : 7
  # Only the account administers the key; access for workloads is granted through IAM (the policy outputs).
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "AccountAdministersKey"
      Effect    = "Allow"
      Principal = { AWS = "arn:aws:iam::${local.account_id}:root" }
      Action    = "kms:*"
      Resource  = "*"
    }]
  })
  tags = local.tags
}

resource "aws_kms_alias" "this" {
  name          = "alias/${module.labels.id}"
  target_key_id = aws_kms_key.this.key_id
}

resource "aws_s3_bucket" "this" {
  bucket        = local.bucket_name
  force_destroy = !local.is_prod
  tags          = local.tags
}

resource "aws_s3_bucket_ownership_controls" "this" {
  bucket = aws_s3_bucket.this.id
  rule {
    object_ownership = "BucketOwnerEnforced"
  }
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
  count  = local.versioning ? 1 : 0
  bucket = aws_s3_bucket.this.id
  versioning_configuration {
    status = "Enabled"
  }
}

# Noncurrent versions cost money forever unless expired.
resource "aws_s3_bucket_lifecycle_configuration" "this" {
  count  = local.versioning ? 1 : 0
  bucket = aws_s3_bucket.this.id
  rule {
    id     = "expire-noncurrent-versions"
    status = "Enabled"
    filter {}
    noncurrent_version_expiration {
      noncurrent_days = var.expire_noncurrent_after_days
    }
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
  # A bucket policy put before the public access block can race with it on real AWS.
  depends_on = [aws_s3_bucket_public_access_block.this]
}

# Prod only: request metrics is a prod feature only because it costs, so dev buckets skip them (an opinion of this product).
resource "aws_s3_bucket_metric" "this" {
  count  = local.is_prod ? 1 : 0
  bucket = aws_s3_bucket.this.id
  name   = "EntireBucket"
}

resource "aws_cloudwatch_metric_alarm" "server_errors" {
  count               = local.is_prod ? 1 : 0
  alarm_name          = "${local.bucket_name}-5xx"
  alarm_description   = "S3 returned 5xx errors for ${local.bucket_name} (s3-bucket product)."
  namespace           = "AWS/S3"
  metric_name         = "5xxErrors"
  dimensions          = { BucketName = local.bucket_name, FilterId = "EntireBucket" }
  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 1
  threshold           = 0
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = var.alarm_topic_arn == null ? [] : [var.alarm_topic_arn]
  tags                = local.tags
}
