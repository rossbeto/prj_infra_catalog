output "topic_arn" {
  description = "ARN of the topic."
  value       = aws_sns_topic.this.arn
}

output "topic_name" {
  description = "Name of the topic (ends in .fifo for FIFO topics)."
  value       = aws_sns_topic.this.name
}

output "kms_key_arn" {
  description = "ARN of the topic's dedicated KMS key."
  value       = aws_kms_key.this.arn
}

# Least-privilege IAM policies, ready to attach to a workload role: this topic and this key only.
output "publish_policy_json" {
  description = "IAM policy JSON: publish to the topic (encrypting with its key)."
  value = jsonencode({
    Version = "2012-10-17"
    Statement = [
      { Sid = "Publish", Effect = "Allow", Action = ["sns:Publish"], Resource = aws_sns_topic.this.arn },
      {
        Sid      = "EncryptMessages", Effect = "Allow", Action = ["kms:GenerateDataKey", "kms:Decrypt"],
        Resource = aws_kms_key.this.arn
      },
    ]
  })
}

output "subscribe_policy_json" {
  description = "IAM policy JSON: subscribe an endpoint to the topic."
  value = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid      = "Subscribe", Effect = "Allow", Action = ["sns:Subscribe", "sns:GetTopicAttributes"],
      Resource = aws_sns_topic.this.arn
    }]
  })
}
