terraform {
  required_version = ">= 1.17.3"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.75"
    }
  }
}

provider "aws" {
  region = var.aws_region
}


# S3 bucket
# ---------------------------------------------------------------------------

resource "aws_s3_bucket" "tfstate" {
  #checkov:skip=CKV_AWS_144:single region by design just for dev environment
  #checkov:skip=CKV_AWS_145:Encrypted with AES2556
  #checkov:skip=CKV2_AWS_62:no consumer for event notifications
  #checkov:skip=CKV_AWS_18:Access logging needs a second logging bucket, which then raises the same findings. CloudTrail covers management activity
  bucket = local.bucket_name
  tags = {
    Project     = "p2-landing-zone"
    Environment = "dev"
    ManagedBy   = "terraform"
  }
}

resource "aws_s3_bucket_versioning" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_public_access_block" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_lifecycle_configuration" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id

  rule {
    id     = "expire-noncurrent-and-multipart"
    status = "Enabled"

    filter {}

    noncurrent_version_expiration {
      noncurrent_days = 90
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }

  depends_on = [aws_s3_bucket_versioning.tfstate]
}


resource "aws_dynamodb_table" "tflocks" {
  #checkov:skip=CKV_AWS_119:Lock records are transient and hold no secrets
  #checkov:skip=CKV_AWS_28:State is protected by S3 versioning, locks are temporary
  name         = "p2-landing-zone-tflock"
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "LockID"

  attribute {
    name = "LockID"
    type = "S"
  }
}
