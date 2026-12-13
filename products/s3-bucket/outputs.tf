output "bucket_name" {
  description = "Name of the bucket."
  value       = aws_s3_bucket.this.bucket
}

output "bucket_arn" {
  description = "ARN of the bucket."
  value       = aws_s3_bucket.this.arn
}

output "kms_key_arn" {
  description = "ARN of the bucket's dedicated KMS key."
  value       = aws_kms_key.this.arn
}

# Least-privilege IAM policies, ready to attach to a workload role: this bucket and this key only.
output "read_policy_json" {
  description = "IAM policy JSON: list the bucket, read objects, decrypt with its key."
  value = jsonencode({
    Version = "2012-10-17"
    Statement = [
      { Sid = "ListBucket", Effect = "Allow", Action = ["s3:ListBucket"], Resource = aws_s3_bucket.this.arn },
      {
        Sid      = "ReadObjects", Effect = "Allow", Action = ["s3:GetObject", "s3:GetObjectVersion"],
        Resource = "${aws_s3_bucket.this.arn}/*"
      },
      { Sid = "DecryptObjects", Effect = "Allow", Action = ["kms:Decrypt"], Resource = aws_kms_key.this.arn },
    ]
  })
}

output "write_policy_json" {
  description = "IAM policy JSON: read access plus writing and deleting objects, encrypting with its key."
  value = jsonencode({
    Version = "2012-10-17"
    Statement = [
      { Sid = "ListBucket", Effect = "Allow", Action = ["s3:ListBucket"], Resource = aws_s3_bucket.this.arn },
      {
        Sid      = "ReadWriteObjects", Effect = "Allow",
        Action   = ["s3:GetObject", "s3:GetObjectVersion", "s3:PutObject", "s3:DeleteObject"],
        Resource = "${aws_s3_bucket.this.arn}/*"
      },
      {
        Sid      = "EncryptDecryptObjects", Effect = "Allow", Action = ["kms:Decrypt", "kms:GenerateDataKey"],
        Resource = aws_kms_key.this.arn
      },
    ]
  })
}
