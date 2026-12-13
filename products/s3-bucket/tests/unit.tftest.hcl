# Unit tests with a mocked AWS provider: no credentials, no network, no emulator.
# `apply` here runs against the mock (computed values become fake strings), so assertions can read ARNs.
mock_provider "aws" {}

override_data {
  target = data.aws_caller_identity.current
  values = { account_id = "111111111111" }
}

variables {
  team        = "payments"
  environment = "dev"
  cost_center = "CC-1001"
  name        = "invoices"
}

run "guardrails_are_fixed" {
  command = apply

  assert {
    condition     = aws_s3_bucket.this.bucket == "payments-dev-invoices-111111111111"
    error_message = "bucket name must be <team>-<env>-<name>-<account id>"
  }
  assert {
    condition = alltrue([
      aws_s3_bucket_public_access_block.this.block_public_acls,
      aws_s3_bucket_public_access_block.this.block_public_policy,
      aws_s3_bucket_public_access_block.this.ignore_public_acls,
      aws_s3_bucket_public_access_block.this.restrict_public_buckets,
    ])
    error_message = "all four public access block settings must be true"
  }
  assert {
    condition     = one(aws_s3_bucket_ownership_controls.this.rule).object_ownership == "BucketOwnerEnforced"
    error_message = "ACLs must be disabled"
  }
  assert {
    condition = alltrue([for r in aws_s3_bucket_server_side_encryption_configuration.this.rule :
      one(r.apply_server_side_encryption_by_default).sse_algorithm == "aws:kms"
      && one(r.apply_server_side_encryption_by_default).kms_master_key_id == aws_kms_key.this.arn
    && r.bucket_key_enabled])
    error_message = "SSE-KMS with the product's own key and a bucket key"
  }
  assert {
    condition     = aws_kms_key.this.enable_key_rotation && aws_kms_key.this.deletion_window_in_days == 7
    error_message = "key rotation on; 7-day deletion window outside prod"
  }
  assert {
    condition = jsondecode(aws_s3_bucket_policy.this.policy).Statement[0] == {
      Sid       = "DenyInsecureTransport"
      Effect    = "Deny"
      Principal = "*"
      Action    = "s3:*"
      Resource  = [aws_s3_bucket.this.arn, "${aws_s3_bucket.this.arn}/*"]
      Condition = { Bool = { "aws:SecureTransport" = "false" } }
    }
    error_message = "the bucket policy must deny requests without TLS"
  }
  assert {
    condition = aws_s3_bucket.this.tags == tomap({
      team                = "payments"
      environment         = "dev"
      cost-center         = "CC-1001"
      data-classification = "internal"
      managed-by          = "platform-products"
      product             = "s3-bucket"
      product-version     = "1.0.0"
    })
    error_message = "the 7 required tags, product and version read from product.yaml"
  }
  assert {
    condition     = aws_s3_bucket.this.force_destroy
    error_message = "dev buckets can be destroyed with their content"
  }
}

run "dev_versioning_on_by_default_with_noncurrent_expiry" {
  command = apply
  variables { expire_noncurrent_after_days = 30 }
  assert {
    condition     = length(aws_s3_bucket_versioning.this) == 1
    error_message = "versioning on by default"
  }
  assert {
    condition     = one(one(aws_s3_bucket_lifecycle_configuration.this[0].rule).noncurrent_version_expiration).noncurrent_days == 30
    error_message = "noncurrent versions expire after the chosen number of days"
  }
}

run "dev_can_turn_versioning_off" {
  command = plan
  variables { versioning = false }
  assert {
    condition     = length(aws_s3_bucket_versioning.this) == 0 && length(aws_s3_bucket_lifecycle_configuration.this) == 0
    error_message = "a dev team may turn versioning off"
  }
}

run "dev_has_no_request_metrics_or_alarm" {
  command = plan
  assert {
    condition     = length(aws_s3_bucket_metric.this) == 0 && length(aws_cloudwatch_metric_alarm.server_errors) == 0
    error_message = "request metrics are a paid feature, off outside prod"
  }
}

run "prod_opinions" {
  command = apply
  variables {
    environment     = "prod"
    versioning      = false
    alarm_topic_arn = "arn:aws:sns:eu-west-1:111111111111:payments-prod-alerts"
  }
  assert {
    condition     = length(aws_s3_bucket_versioning.this) == 1
    error_message = "prod forces versioning on, even when the request says false"
  }
  assert {
    condition     = !aws_s3_bucket.this.force_destroy && aws_kms_key.this.deletion_window_in_days == 30
    error_message = "prod: no force_destroy, 30-day key deletion window"
  }
  assert {
    condition     = aws_cloudwatch_metric_alarm.server_errors[0].alarm_actions == toset(["arn:aws:sns:eu-west-1:111111111111:payments-prod-alerts"])
    error_message = "prod: the 5xx alarm notifies the alarm topic"
  }
  assert {
    condition     = aws_cloudwatch_metric_alarm.server_errors[0].dimensions.FilterId == aws_s3_bucket_metric.this[0].name
    error_message = "the alarm watches the request-metrics filter"
  }
}

run "read_policy_is_least_privilege" {
  command = apply
  assert {
    condition = jsondecode(output.read_policy_json).Statement == [
      { Sid = "ListBucket", Effect = "Allow", Action = ["s3:ListBucket"], Resource = aws_s3_bucket.this.arn },
      {
        Sid      = "ReadObjects", Effect = "Allow", Action = ["s3:GetObject", "s3:GetObjectVersion"],
        Resource = "${aws_s3_bucket.this.arn}/*"
      },
      { Sid = "DecryptObjects", Effect = "Allow", Action = ["kms:Decrypt"], Resource = aws_kms_key.this.arn },
    ]
    error_message = "read policy: exactly these actions, on this bucket and this key only"
  }
  assert {
    condition     = !strcontains(output.write_policy_json, "*\"]") && !strcontains(output.write_policy_json, "\"Resource\":\"*\"")
    error_message = "the write policy must not use wildcard resources"
  }
}

run "rejects_expiry_out_of_range" {
  command = plan
  variables { expire_noncurrent_after_days = 0 }
  expect_failures = [var.expire_noncurrent_after_days]
}

run "rejects_fractional_expiry" {
  command = plan
  variables { expire_noncurrent_after_days = 1.5 }
  expect_failures = [var.expire_noncurrent_after_days]
}
