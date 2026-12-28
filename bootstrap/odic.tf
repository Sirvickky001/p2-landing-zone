locals {
  github_owner       = "Sirvickky001"
  github_repo        = "p2-landing-zone"
  github_owner_id    = 183604134
  github_repo_id     = 1499229641
  github_environment = "dev"
  state_bucket_arn   = "arn:aws:s3:::p2lock-bucket"
  lock_table_arn     = "arn:aws:dynamodb:us-east-1:409400548514:table/p2-landing-zone-tflock"
}

resource "aws_iam_openid_connect_provider" "github" {
  url            = "https://token.actions.githubusercontent.com"
  client_id_list = ["sts.amazonaws.com"]

  tags = {
    Name = "github-actions-oidc"
  }
}

#plan-role-to-assume

data "aws_iam_policy_document" "github_plan_assume" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github.arn]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values   = ["repo:${local.github_owner}@${local.github_owner_id}/${local.github_repo}@${local.github_repo_id}:pull_request"]
    }
  }
}

resource "aws_iam_role" "github_plan" {
  name               = "p2-github-plan"
  assume_role_policy = data.aws_iam_policy_document.github_plan_assume.json
  description        = "Assumed by GitHub Actions for terraform plan on pull requests"
}

resource "aws_iam_role_policy_attachment" "github_plan_readonly" {
  role       = aws_iam_role.github_plan.name
  policy_arn = "arn:aws:iam::aws:policy/ReadOnlyAccess"
}

data "aws_iam_policy_document" "github_plan_state_lock" {
  statement {
    sid    = "ReadStateBucket"
    effect = "Allow"
    actions = [
      "s3:GetObject",
      "s3:ListBucket",
    ]
    resources = [
      local.state_bucket_arn,
      "${local.state_bucket_arn}/*",
    ]
  }

  statement {
    sid    = "WriteLockTable"
    effect = "Allow"
    actions = [
      "dynamodb:GetItem",
      "dynamodb:PutItem",
      "dynamodb:DeleteItem",
    ]
    resources = [local.lock_table_arn]
  }
}

resource "aws_iam_role_policy" "github_plan_state_lock" {
  name   = "p2-github-plan-tfstate-lock"
  role   = aws_iam_role.github_plan.id
  policy = data.aws_iam_policy_document.github_plan_state_lock.json
}



data "aws_iam_policy_document" "github_apply_assume" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github.arn]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values   = ["repo:${local.github_owner}@${local.github_owner_id}/${local.github_repo}@${local.github_repo_id}:environment:dev"]
    }
  }
}

resource "aws_iam_role" "github_apply" {
  name               = "p2-github-apply"
  assume_role_policy = data.aws_iam_policy_document.github_apply_assume.json
  description        = "Assumed by GitHub Actions for terraform apply after merge"
}

resource "aws_iam_role_policy_attachment" "github_apply_power_user" {
  role       = aws_iam_role.github_apply.name
  policy_arn = "arn:aws:iam::aws:policy/PowerUserAccess"
}

data "aws_caller_identity" "current" {}

data "aws_iam_policy_document" "github_apply_iam" {
  statement {
    sid    = "ManageLandingZoneIAM"
    effect = "Allow"
    actions = [
      "iam:CreateRole",
      "iam:DeleteRole",
      "iam:GetRole",
      "iam:PassRole",
      "iam:AttachRolePolicy",
      "iam:DetachRolePolicy",
      "iam:PutRolePolicy",
      "iam:DeleteRolePolicy",
      "iam:GetRolePolicy",
      "iam:ListRolePolicies",
      "iam:ListAttachedRolePolicies",
      "iam:TagRole",
      "iam:UntagRole",
    ]
    resources = ["arn:aws:iam::${data.aws_caller_identity.current.account_id}:role/p2-dev-*", ]
  }

  statement {
    sid    = "ManageLandingZoneInstanceProfiles"
    effect = "Allow"
    actions = [
      "iam:CreateInstanceProfile",
      "iam:DeleteInstanceProfile",
      "iam:GetInstanceProfile",
      "iam:AddRoleToInstanceProfile",
      "iam:RemoveRoleFromInstanceProfile",
      "iam:TagInstanceProfile",
    ]
    resources = [
      "arn:aws:iam::${data.aws_caller_identity.current.account_id}:instance-profile/p2-dev-*",
    ]
  }
}

resource "aws_iam_role_policy" "github_apply_iam" {
  name   = "p2-github-apply-iam"
  role   = aws_iam_role.github_apply.id
  policy = data.aws_iam_policy_document.github_apply_iam.json
}

output "github_oidc_provider_arn" {
  value       = aws_iam_openid_connect_provider.github.arn
  description = "ARN of the GitHub Actions OIDC provider"
}

output "github_plan_role_arn" {
  value       = aws_iam_role.github_plan.arn
  description = "IAM role ARN for PR terraform plan workflows"
}

output "github_apply_role_arn" {
  value       = aws_iam_role.github_apply.arn
  description = "IAM role ARN for merged terraform apply workflows"
}
