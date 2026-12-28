output "instance_id" {
  value       = aws_instance.hardened.id
  description = "ID of the hardened EC2 instance."
}

output "public_ip" {
  value       = aws_instance.hardened.public_ip
  description = "Public IPv4 address assigned to the instance."
}

output "security_group_id" {
  value       = aws_security_group.hardened_ssm_only.id
  description = "ID of the zero-ingress SSM-only security group."
}

output "instance_profile_arn" {
  value       = aws_iam_instance_profile.ec2_ssm.arn
  description = "ARN of the EC2 SSM instance profile."
}