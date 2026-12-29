terraform {
  required_version = ">= 1.13.0, < 2.0.0"
}

locals {
  catalog   = jsondecode(file("${path.module}/catalog.json"))
  workloads = { for item in local.catalog.workloads : item.environment => item }
}

output "workloads" {
  value = local.workloads
  precondition {
    condition     = toset(keys(local.workloads)) == toset(["dev", "uat", "prod", "infrastructure"]) && alltrue([for env, item in local.workloads : item.name == env && item.ou == (env == "infrastructure" ? "Infrastructure" : "Workloads") && can(regex("^[a-z][a-z0-9-]+$", env))])
    error_message = "Expected the infrastructure account in Infrastructure and dev, uat and prod in Workloads."
  }
}
