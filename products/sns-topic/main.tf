# sns-topic: an encrypted topic for one account.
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
  is_prod      = module.labels.is_prod
  tags         = module.labels.tags
  account_id   = data.aws_caller_identity.current.account_id
  account_root = "arn:aws:iam::${local.account_id}:root"
  topic_name   = var.fifo ? "${module.labels.id}.fifo" : module.labels.id
}

resource "aws_kms_key" "this" {
  description             = "sns-topic ${local.topic_name}"
  enable_key_rotation     = true
  deletion_window_in_days = local.is_prod ? 30 : 7
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "AccountAdministersKey"
        Effect    = "Allow"
        Principal = { AWS = local.account_root }
        Action    = "kms:*"
        Resource  = "*"
      },
      {
        # Without this, CloudWatch alarms cannot publish to an encrypted topic, and nothing tells you.
        Sid       = "CloudWatchAlarmsPublish"
        Effect    = "Allow"
        Principal = { Service = "cloudwatch.amazonaws.com" }
        Action    = ["kms:Decrypt", "kms:GenerateDataKey*"]
        Resource  = "*"
        Condition = { StringEquals = { "aws:SourceAccount" = local.account_id } }
      },
    ]
  })
  tags = local.tags
}

resource "aws_kms_alias" "this" {
  name          = "alias/${module.labels.id}"
  target_key_id = aws_kms_key.this.key_id
}

resource "aws_sns_topic" "this" {
  name              = local.topic_name
  fifo_topic        = var.fifo
  kms_master_key_id = aws_kms_key.this.arn
  tags              = local.tags
}

resource "aws_sns_topic_policy" "this" {
  arn = aws_sns_topic.this.arn
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "AccountPublishSubscribe"
        Effect    = "Allow"
        Principal = { AWS = local.account_root }
        Action    = ["sns:Publish", "sns:Subscribe", "sns:GetTopicAttributes"]
        Resource  = aws_sns_topic.this.arn
      },
      {
        Sid       = "CloudWatchAlarmsPublish"
        Effect    = "Allow"
        Principal = { Service = "cloudwatch.amazonaws.com" }
        Action    = "sns:Publish"
        Resource  = aws_sns_topic.this.arn
        Condition = { StringEquals = { "aws:SourceAccount" = local.account_id } }
      },
      {
        Sid       = "DenyInsecureTransport"
        Effect    = "Deny"
        Principal = "*"
        Action    = "sns:Publish"
        Resource  = aws_sns_topic.this.arn
        Condition = { Bool = { "aws:SecureTransport" = "false" } }
      },
    ]
  })
}

resource "aws_cloudwatch_metric_alarm" "delivery_failures" {
  alarm_name          = "${local.topic_name}-delivery-failures"
  alarm_description   = "SNS could not deliver messages from ${local.topic_name} (sns-topic product)."
  namespace           = "AWS/SNS"
  metric_name         = "NumberOfNotificationsFailed"
  dimensions          = { TopicName = aws_sns_topic.this.name }
  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 1
  threshold           = 0
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = var.alarm_topic_arn == null ? [] : [var.alarm_topic_arn]
  tags                = local.tags
}
