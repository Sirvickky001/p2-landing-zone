data "aws_caller_identity" "current" {}
data "aws_region" "current" {}
data "aws_partition" "current" {}

locals {
  trail_name    = "${var.name_prefix}-cloudtrail"
  trail_bucket  = "${var.name_prefix}-cloudtrail-${data.aws_caller_identity.current.account_id}-${data.aws_region.current.name}"
  config_bucket = "${var.name_prefix}-config-${data.aws_caller_identity.current.account_id}-${data.aws_region.current.name}"
  trail_arn     = "arn:${data.aws_partition.current.partition}:cloudtrail:${data.aws_region.current.name}:${data.aws_caller_identity.current.account_id}:trail/${local.trail_name}"
}

