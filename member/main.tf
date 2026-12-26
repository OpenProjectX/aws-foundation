terraform {
  required_version = ">= 1.13.0, < 2.0.0"
  required_providers {
    aws = { source = "hashicorp/aws", version = "6.75.0" }
  }
  backend "s3" {
    region       = "us-east-1"
    encrypt      = true
    use_lockfile = true
  }
}
variable "account_id" {
  type = string
  validation {
    condition     = can(regex("^[0-9]{12}$", var.account_id))
    error_message = "Supply the target member ID."
  }
}
variable "environment" {
  type = string
  validation {
    condition     = contains(["dev", "uat", "prod"], var.environment)
    error_message = "Expected dev, uat or prod."
  }
}
variable "subject" {
  type = string
  validation {
    condition     = can(regex("^repo:OpenProjectX@[0-9]+/aws-foundation@[0-9]+$", var.subject))
    error_message = "Only the immutable foundation repository prefix is supported."
  }
}
provider "aws" {
  region              = "us-east-1"
  allowed_account_ids = [var.account_id]
  assume_role {
    role_arn     = "arn:aws:iam::${var.account_id}:role/OrganizationAccountAccessRole"
    session_name = "OpenTofuMemberBootstrap"
  }
}

locals {
  host  = "token.actions.githubusercontent.com"
  modes = toset(["plan", "apply"])
  path  = "/opx/${var.environment}/foundation/smoke"
  trust = { for mode in local.modes : mode => jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRoleWithWebIdentity"
      Principal = { Federated = "arn:aws:iam::${var.account_id}:oidc-provider/${local.host}" }
      Condition = { StringEquals = {
        "${local.host}:aud" = "sts.amazonaws.com"
        "${local.host}:ref" = "refs/heads/main"
        "${local.host}:sub" = "${var.subject}:environment:${var.environment}-${mode}"
      } }
    }]
  }) }
  access = { for mode in local.modes : mode => jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = concat(["ssm:GetParameter", "ssm:ListTagsForResource"], mode == "apply" && var.environment == "dev" ? ["ssm:PutParameter", "ssm:AddTagsToResource"] : [])
      Resource = "arn:aws:ssm:us-east-1:${var.account_id}:parameter${local.path}"
    }]
  }) }
}

resource "aws_iam_openid_connect_provider" "github" {
  url            = "https://${local.host}"
  client_id_list = ["sts.amazonaws.com"]
  lifecycle { prevent_destroy = true }
}
resource "aws_iam_role" "runner" {
  for_each             = local.modes
  depends_on           = [aws_iam_openid_connect_provider.github]
  name                 = "OpenProjectX-${var.environment}-${each.key}"
  assume_role_policy   = local.trust[each.key]
  max_session_duration = 3600
}
resource "aws_iam_role_policy" "smoke" {
  for_each = local.modes
  name     = "FoundationSmoke"
  role     = aws_iam_role.runner[each.key].name
  policy   = local.access[each.key]
}
