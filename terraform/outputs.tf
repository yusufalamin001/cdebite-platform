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

output "redshift_endpoint" {
  description = "Redshift Serverless endpoint address"
  value       = aws_redshiftserverless_workgroup.main.endpoint[0].address
}

output "redshift_admin_secret_arn" {
  description = "Secrets Manager ARN holding the admin password"
  value       = aws_redshiftserverless_namespace.main.admin_password_secret_arn
}