mock_provider "aws" {}
variables {
  account_id  = "000000000000"
  environment = "dev"
  subject     = "repo:OpenProjectX@1/aws-foundation@2"
}
run "dev" {
  command = plan
  assert {
    condition     = !strcontains(local.access["plan"], "PutParameter") && strcontains(local.access["apply"], "PutParameter") && strcontains(local.trust["apply"], ":environment:dev-apply")
    error_message = "Separate plan and apply credentials."
  }
}
run "prod" {
  command = plan
  variables {
    environment = "prod"
  }
  assert {
    condition     = !strcontains(local.access["apply"], "PutParameter") && strcontains(local.trust["apply"], ":environment:prod-apply")
    error_message = "Production must remain read only."
  }
}
run "uat" {
  command = plan
  variables {
    environment = "uat"
  }
  assert {
    condition     = !strcontains(local.access["apply"], "PutParameter") && strcontains(local.trust["plan"], ":environment:uat-plan")
    error_message = "UAT must remain read only."
  }
}
