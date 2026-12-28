data "aws_caller_identity" "current" {}

resource "aws_s3_bucket" "raw_data" {
  bucket = "${var.project}-raw-${var.environment}-${data.aws_caller_identity.current.account_id}"
}


resource "aws_s3_bucket_versioning" "raw_data" {
  bucket = aws_s3_bucket.raw_data.id
  versioning_configuration {
    status = "Enabled"
  }
}


resource "aws_s3_bucket_public_access_block" "raw_data" {
  bucket = aws_s3_bucket.raw_data.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}