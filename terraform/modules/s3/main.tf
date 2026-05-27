###############################################################################
# S3 buckets for the pipeline:
#   raw:       sensor csvs uploaded via pre-signed url
#   cleaned:   output of glue job 1 (cleaned csv)
#   parquet:   output of glue job 2 (parquet)
#   models:    trained sagemaker models
#   artifacts: lambda zips, glue scripts, spring boot jar
###############################################################################

locals {
  buckets = ["raw", "cleaned", "parquet", "models", "artifacts"]
}

# Random suffix so bucket names are globally unique on each apply
resource "random_id" "suffix" {
  byte_length = 4
}

resource "aws_s3_bucket" "this" {
  for_each      = toset(local.buckets)
  bucket        = "${var.name_prefix}-${each.key}-${random_id.suffix.hex}"
  force_destroy = true
}

resource "aws_s3_bucket_versioning" "this" {
  for_each = aws_s3_bucket.this
  bucket   = each.value.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "this" {
  for_each = aws_s3_bucket.this
  bucket   = each.value.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_public_access_block" "this" {
  for_each                = aws_s3_bucket.this
  bucket                  = each.value.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# CORS on the raw bucket so the pre-signed PUT works from a browser/uploader
resource "aws_s3_bucket_cors_configuration" "raw" {
  bucket = aws_s3_bucket.this["raw"].id
  cors_rule {
    allowed_methods = ["PUT", "POST", "GET"]
    allowed_origins = ["*"]
    allowed_headers = ["*"]
    expose_headers  = ["ETag"]
    max_age_seconds = 3000
  }
}
