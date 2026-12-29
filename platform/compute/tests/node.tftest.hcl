mock_provider "aws" {
  mock_data "aws_ami" {
    defaults = { id = "ami-00000000000000000" }
  }
}
variables {
  infrastructure_account = "111111111111"
  management_account     = "222222222222"
  region                 = "us-east-1"
  instance_profile       = "identity"
  ami_id                 = "ami-00000000000000000"
}
run "private_x86" {
  command = plan
  assert {
    condition     = aws_instance.identity.instance_type == "t3.xlarge" && length(aws_security_group.node.ingress) == 0 && one(aws_instance.identity.root_block_device).encrypted && one(aws_instance.identity.metadata_options).http_tokens == "required"
    error_message = "Use the x86 pilot with encrypted storage, no ingress and IMDSv2."
  }
}
run "reject_management" {
  command = plan
  variables {
    infrastructure_account = "222222222222"
  }
  expect_failures = [aws_instance.identity]
}
