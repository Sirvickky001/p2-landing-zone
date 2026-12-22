variable "aws_region" {
  description = "AWS region to deploy into"
  type        = string
  default     = "us-east-1"
}

variable "bucket_name_prefix" {
  description = "Prefix used to build the S3 bucket name"
  type        = string
  default     = "p2lock-bucket"
}

variable "environment" {
  description = "Deployment environment (e.g. production, staging, dev)"
  type        = string
  default     = "deployment"
}

locals {
  bucket_name = var.bucket_name_prefix
}