output "raw_bucket_name" {
  description = "Name of the raw data bucket"
  value       = aws_s3_bucket.raw_data.bucket
}

output "raw_bucket_arn" {
  description = "ARN of the raw data bucket, used in IAM policies"
  value       = aws_s3_bucket.raw_data.arn
}

output "redshift_role_arn" {
  description = "IAM role Redshift assumes to read the raw bucket"
  value       = aws_iam_role.redshift.arn
}