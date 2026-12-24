variable "vpc_cidr" {
  type        = string
  default     = "10.20.0.0/16"
  description = "CIDR block For the landing zone VPC"
}

variable "name_prefix" {
  type        = string
  description = "Prefix applied to resource names"
}

variable "az_count" {
  type        = number
  default     = 2
  description = "Number of Availability Zones to span"
}
