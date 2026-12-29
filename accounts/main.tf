terraform {
  required_version = "= 1.13.13"
  required_providers {
    aws = { source = "hashicorp/aws", version = "= 6.75.0" }
  }
  backend "s3" {
    region       = "us-east-1"
    key          = "accounts/terraform.tfstate"
    encrypt      = true
    use_lockfile = true
  }
}

variable "management_account" { type = string }
variable "organization_id" { type = string }
variable "emails" {
  type      = map(string)
  sensitive = true
  validation {
    condition     = length(distinct(values(var.emails))) == length(var.emails) && alltrue([for email in values(var.emails) : can(regex("^[^@ ]+@[^@ ]+$", email))])
    error_message = "Provide unique account email addresses."
  }
}

provider "aws" {
  region              = "us-east-1"
  allowed_account_ids = [var.management_account]
}

locals {
  workloads = { for item in jsondecode(file("${path.module}/../catalog.json")).workloads : item.environment => item }
}

data "aws_organizations_organization" "current" {}

resource "aws_organizations_organizational_unit" "workloads" {
  for_each  = toset(["Workloads", "Infrastructure"])
  name      = each.key
  parent_id = one(data.aws_organizations_organization.current.roots).id
  lifecycle {
    prevent_destroy = true
    precondition {
      condition     = data.aws_organizations_organization.current.id == var.organization_id && toset(keys(local.workloads)) == toset(keys(var.emails)) && toset(keys(local.workloads)) == toset(["dev", "uat", "prod", "infrastructure"])
      error_message = "Unexpected organization or incomplete account catalog and email mapping."
    }
  }
}

resource "aws_organizations_account" "workload" {
  for_each  = local.workloads
  name      = each.value.name
  email     = var.emails[each.key]
  parent_id = aws_organizations_organizational_unit.workloads[each.value.ou].id
  tags      = { Environment = each.key, ManagedBy = "OpenTofu" }
  lifecycle {
    prevent_destroy = true
    precondition {
      condition     = each.value.name == each.key && each.value.ou == (each.key == "infrastructure" ? "Infrastructure" : "Workloads")
      error_message = "Account name or OU does not match the catalog."
    }
  }
}
