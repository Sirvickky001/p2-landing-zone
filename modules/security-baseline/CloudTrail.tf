data "aws_caller_identity" "current" {}
data "aws_region" "current" {}

locals {
  trail_name    = "p2-dev-cloudtrail"
  trail_bucket  = "p2-dev-cloudtrail-{data.aws_caller_identity.current.account_id}-${data.aws_region.current.region}"
  config_bucket = "p2-dev-config-${data.aws_caller_identity.current.account_id}-${data.aws_region.current.region}"
  trail_arn     = "arn:${data.aws_partition.current.partition}:cloudtrail:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:trail/${local.trail_name}"
}

data "aws_partition" "current" {}

resource "aws_s3_bucket" "cloudtrail" {
  #checkov:skip=CKV_AWS_144:single region by design just for dev environment
  #checkov:skip=CKV_AWS_18:Access logging needs a second logging bucket, which then raises the same findings. CloudTrail covers management activity
  #checkov:skip=CKV_AWS_145:Encrypted with AES2556
  #checkov:skip=CKV2_AWS_62:no consumer for event notifications
  bucket        = local.trail_bucket
  force_destroy = false
}

resource "aws_s3_bucket_public_access_block" "cloudtrail" {
  bucket = aws_s3_bucket.cloudtrail.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_versioning" "cloudtrail" {
  bucket = aws_s3_bucket.cloudtrail.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "cloudtrail" {
  bucket = aws_s3_bucket.cloudtrail.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "aws:kms"
    }
    bucket_key_enabled = true
  }

}

resource "aws_s3_bucket_lifecycle_configuration" "cloudtrail" {
  bucket = aws_s3_bucket.cloudtrail.id

  rule {
    id     = "expire-old-logs-and-versions"
    status = "Enabled"

    filter {}

    expiration {
      days = 365
    }

    noncurrent_version_expiration {
      noncurrent_days = 90
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }

  depends_on = [aws_s3_bucket_versioning.cloudtrail]
}

data "aws_iam_policy_document" "cloudtrail_bucket_policy" {
  statement {
    sid    = "AWSCloudTrailCheck"
    effect = "Allow"

    principals {
      type        = "Service"
      identifiers = ["cloudtrail.amazonaws.com"]
    }

    actions   = ["s3.GetBucketAcl"]
    resources = [aws_s3_bucket.cloudtrail.arn]

    condition {
      test     = "ArnEquals"
      variable = "aws:SourceArn"
      values   = [local.trail_arn]
    }
  }

  statement {
    sid    = "AWSCloudTrailWrite"
    effect = "Allow"

    principals {
      type        = "Service"
      identifiers = ["cloudtrail.amazonaws.com"]
    }

    actions   = ["s3:PutObject"]
    resources = ["${aws_s3_bucket.cloudtrail.arn}/AWSLogs/${data.aws_caller_identity.current.account_id}}/*"]


    condition {
      test     = "StringEquals"
      variable = "s3:x-am-acl"
      values   = ["bucket-owner-full-control"]
    }

    condition {
      test     = "ArnEquals"
      variable = "aws:SourceArn"
      values   = [local.trail_arn]
    }
  }
}

resource "aws_s3_bucket_policy" "cloudtrail" {
  bucket = aws_s3_bucket.cloudtrail.id
  policy = data.aws_iam_policy_document.cloudtrail_bucket_policy.json

  depends_on = [aws_s3_bucket_public_access_block.cloudtrail]
}

resource "aws_cloudtrail" "audit" {
  #checkov:skip=CKV_AWS_35:Logs are encrypted at rest with S3's default encryption. A customer managed key adds key policy complexity and cost. It's the first hardening step I'd add for production
  #checkov:skip=CKV_AWS_252:Nothing consumes the notifications yet. Project 5 adds alerting through EventBridge
  #checkov:skip=CKV2_AWS_10:EventBridge receives management events directly, and CloudWatch Logs adds ingestion cost. Revisit if I add metric filters and alarms
  name                          = local.trail_name
  s3_bucket_name                = aws_s3_bucket.cloudtrail.id
  include_global_service_events = true
  is_multi_region_trail         = true
  enable_log_file_validation    = true

  depends_on = [aws_s3_bucket_policy.cloudtrail]
}