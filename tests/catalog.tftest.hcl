run "existing_workloads" {
  command = plan
  assert {
    condition     = alltrue([for env in ["dev", "uat", "prod"] : contains(keys(output.workloads), env)])
    error_message = "An existing environment is missing."
  }
}
