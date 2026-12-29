run "existing_workloads" {
  assert {
    condition     = output.workloads["infrastructure"].ou == "Infrastructure" && length(output.workloads) == 4
    error_message = "Expected a separate infrastructure account."
  }
  command = plan
  assert {
    condition     = alltrue([for env in ["dev", "uat", "prod"] : contains(keys(output.workloads), env)])
    error_message = "An existing environment is missing."
  }
}
