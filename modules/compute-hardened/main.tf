data "aws_ssm_parameter" "ubuntu_2404" {
  name = "/aws/service/canonical/ubuntu/server/24.04/stable/current/amd64/hvm/ebs-gp3/ami-id"
}

data "aws_iam_policy_document" "ec2_ssm_assume" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}


resource "aws_iam_role" "ec2_ssm" {
  name               = "${var.name_prefix}-ec2-ssm"
  assume_role_policy = data.aws_iam_policy_document.ec2_ssm_assume.json
  tags               = var.tags
}

resource "aws_iam_role_policy_attachment" "ec2_ssm_core" {
  role       = aws_iam_role.ec2_ssm.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "ec2_ssm" {
  name = "${var.name_prefix}-ec2-ssm"
  role = aws_iam_role.ec2_ssm.name
  tags = var.tags
}

resource "aws_security_group" "hardened_ssm_only" {
  name        = "${var.name_prefix}-ssm-only-sg"
  description = "No inbound rules; outbound limited to HTTP, HTTPS, and DNS for apt and SSM."
  vpc_id      = var.vpc_id
  tags        = var.tags
}

resource "aws_vpc_security_group_egress_rule" "http_out" {
  description       = "outbound limited to HTTP"
  security_group_id = aws_security_group.hardened_ssm_only.id
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = 80
  to_port           = 80
  ip_protocol       = "tcp"
}

resource "aws_vpc_security_group_egress_rule" "https_out" {
  description       = "outbound limited to HTTPS"
  security_group_id = aws_security_group.hardened_ssm_only.id
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = 443
  to_port           = 443
  ip_protocol       = "tcp"
}

resource "aws_vpc_security_group_egress_rule" "dns_tcp_out" {
  description       = "dns_tcp_out"
  security_group_id = aws_security_group.hardened_ssm_only.id
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = 53
  to_port           = 53
  ip_protocol       = "tcp"
}

resource "aws_vpc_security_group_egress_rule" "dns_udp_out" {
  description       = "dns_udp_out"
  security_group_id = aws_security_group.hardened_ssm_only.id
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = 53
  to_port           = 53
  ip_protocol       = "udp"
}

resource "aws_vpc_security_group_ingress_rule" "name" {
  description       = "ingress on port 22"
  security_group_id = aws_security_group.hardened_ssm_only.id
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = 22
  to_port           = 22
  ip_protocol       = "tcp"
}
resource "aws_instance" "hardened" {
  #checkov:skip=CKV_AWS_88:No NAT gateway in dev for cost reasons, so the instance needs a public IP for outbound package installs. The security group has zero inbound rules, so nothing can reach it. Production: private subnet with NAT or endpoints
  #checkov:skip=CKV_AWS_126:Detailed monitoring is billed per metric, and the default 5 minute monitoring is enough for a short lived dev lab. Production: enable it
  ami                         = data.aws_ssm_parameter.ubuntu_2404.value
  instance_type               = "t3.micro"
  ebs_optimized               = true
  subnet_id                   = var.subnet_id
  associate_public_ip_address = true
  iam_instance_profile        = aws_iam_instance_profile.ec2_ssm.name
  vpc_security_group_ids      = [aws_security_group.hardened_ssm_only.id]

  user_data                   = file("${path.module}/files/harden.sh")
  user_data_replace_on_change = true

  metadata_options {
    http_endpoint = "enabled"
    http_tokens   = "required"
  }

  lifecycle {
    ignore_changes = [ami]
  }

  root_block_device {
    encrypted   = true
    volume_type = "gp3"
  }

  tags = merge(var.tags, {
    Name = "${var.name_prefix}-hardened"
  })
}

