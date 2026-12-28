variable "name_prefix" {
  type        = string
  description = "Prefix starting with p2-dev- used for the EC2 SSM role, instance profile, and security group."
}

variable "vpc_id" {
  type        = string
  description = "VPC ID from the network module"
}

variable "subnet_id" {
  type        = string
  description = "Public subnet ID from the network module"
}

variable "tags" {
  type        = map(string)
  default     = {}
  description = "Common tags applied to module resources."
}