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
    condition     = alltrue([for env, item in local.workloads : item.name == "opx-${env}" && item.ou == "OpenProjectX" && can(regex("^[a-z][a-z0-9-]+$", env))])
    error_message = "Expected opx-<environment> in the OpenProjectX OU."
  }
}
