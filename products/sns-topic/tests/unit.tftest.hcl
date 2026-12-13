# Unit tests with a mocked AWS provider: no credentials, no network, no emulator.
# Realistic ARNs: aws_sns_topic_policy validates the ARN format even under a mock.
mock_provider "aws" {
  mock_resource "aws_sns_topic" {
    defaults = { arn = "arn:aws:sns:eu-west-1:111111111111:mock-topic" }
  }
  mock_resource "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:eu-west-1:111111111111:key/00000000-0000-0000-0000-000000000000" }
  }
}

override_data {
  target = data.aws_caller_identity.current
  values = { account_id = "111111111111" }
}

variables {
  team        = "payments"
  environment = "dev"
  cost_center = "CC-1001"
  name        = "order-events"
}

run "guardrails_are_fixed" {
  command = apply

  assert {
    condition     = aws_sns_topic.this.name == "payments-dev-order-events" && !aws_sns_topic.this.fifo_topic
    error_message = "standard topic named <team>-<env>-<name>"
  }
  assert {
    condition     = aws_sns_topic.this.kms_master_key_id == aws_kms_key.this.arn && aws_kms_key.this.enable_key_rotation
    error_message = "the topic is encrypted with its own rotated key"
  }
  assert {
    condition = contains(jsondecode(aws_kms_key.this.policy).Statement, {
      Sid       = "CloudWatchAlarmsPublish"
      Effect    = "Allow"
      Principal = { Service = "cloudwatch.amazonaws.com" }
      Action    = ["kms:Decrypt", "kms:GenerateDataKey*"]
      Resource  = "*"
      Condition = { StringEquals = { "aws:SourceAccount" = "111111111111" } }
    })
    error_message = "the key policy must let CloudWatch alarms use the key, from this account only"
  }
  assert {
    condition = contains(jsondecode(aws_sns_topic_policy.this.policy).Statement, {
      Sid       = "DenyInsecureTransport"
      Effect    = "Deny"
      Principal = "*"
      Action    = "sns:Publish"
      Resource  = aws_sns_topic.this.arn
      Condition = { Bool = { "aws:SecureTransport" = "false" } }
    })
    error_message = "publishing without TLS must be denied"
  }
  assert {
    condition = alltrue([for s in jsondecode(aws_sns_topic_policy.this.policy).Statement :
    s.Effect == "Deny" || s.Principal == { AWS = "arn:aws:iam::111111111111:root" } || s.Condition.StringEquals["aws:SourceAccount"] == "111111111111"])
    error_message = "every Allow is limited to this account"
  }
  assert {
    condition = aws_sns_topic.this.tags == tomap({
      team                = "payments"
      environment         = "dev"
      cost-center         = "CC-1001"
      data-classification = "internal"
      managed-by          = "platform-products"
      product             = "sns-topic"
      product-version     = "1.0.0"
    })
    error_message = "the 7 required tags, product and version read from product.yaml"
  }
  assert {
    condition     = aws_kms_key.this.deletion_window_in_days == 7
    error_message = "7-day key deletion window outside prod"
  }
}

run "fifo_adds_suffix" {
  command = plan
  variables { fifo = true }
  assert {
    condition     = aws_sns_topic.this.name == "payments-dev-order-events.fifo" && aws_sns_topic.this.fifo_topic
    error_message = "FIFO topics end in .fifo"
  }
}

run "delivery_failure_alarm_always_present" {
  command = plan
  assert {
    condition     = aws_cloudwatch_metric_alarm.delivery_failures.metric_name == "NumberOfNotificationsFailed" && length(aws_cloudwatch_metric_alarm.delivery_failures.alarm_actions) == 0
    error_message = "every topic gets the alarm; no action unless an alarm topic is given"
  }
}

run "prod_alarm_wired_and_longer_key_window" {
  command = plan
  variables {
    environment     = "prod"
    alarm_topic_arn = "arn:aws:sns:eu-west-1:111111111111:payments-prod-alerts"
  }
  assert {
    condition     = aws_cloudwatch_metric_alarm.delivery_failures.alarm_actions == toset(["arn:aws:sns:eu-west-1:111111111111:payments-prod-alerts"])
    error_message = "the alarm notifies the alarm topic"
  }
  assert {
    condition     = aws_kms_key.this.deletion_window_in_days == 30
    error_message = "prod: 30-day key deletion window"
  }
}

run "publish_policy_scoped_to_topic_and_key" {
  command = apply
  assert {
    condition = jsondecode(output.publish_policy_json).Statement == [
      { Sid = "Publish", Effect = "Allow", Action = ["sns:Publish"], Resource = aws_sns_topic.this.arn },
      {
        Sid      = "EncryptMessages", Effect = "Allow", Action = ["kms:GenerateDataKey", "kms:Decrypt"],
        Resource = aws_kms_key.this.arn
      },
    ]
    error_message = "publish policy: exactly these actions, on this topic and this key only"
  }
}
