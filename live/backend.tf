terraform {
  backend "s3" {
    region       = "us-east-1"
    key          = "foundation/management/terraform.tfstate"
    encrypt      = true
    use_lockfile = true
  }
}
