terraform {
  required_version = "= 1.13.13"
  required_providers {
    aws = { source = "hashicorp/aws", version = "= 6.75.0" }
  }
  backend "s3" {
    region       = "us-east-1"
    key          = "platform/infrastructure.tfstate"
    encrypt      = true
    use_lockfile = true
  }
}

variable "infrastructure_account" { type = string }
variable "management_account" { type = string }
variable "region" { type = string }
variable "ami_id" { type = string }
variable "instance_profile" { type = string }

provider "aws" {
  region              = var.region
  allowed_account_ids = [var.infrastructure_account]
  default_tags {
    tags = { Application = "identity", ManagedBy = "OpenTofu" }
  }
}

data "aws_ami" "linux" {
  owners = ["amazon"]
  filter {
    name   = "image-id"
    values = [var.ami_id]
  }
  filter {
    name   = "architecture"
    values = ["x86_64"]
  }
  filter {
    name   = "name"
    values = ["al2023-ami-2023.*-kernel-*-x86_64"]
  }
}
resource "aws_vpc" "platform" {
  cidr_block           = "10.84.0.0/16"
  enable_dns_hostnames = true
}
resource "aws_internet_gateway" "platform" { vpc_id = aws_vpc.platform.id }
resource "aws_subnet" "node" {
  vpc_id     = aws_vpc.platform.id
  cidr_block = "10.84.1.0/24"
}
resource "aws_route_table" "platform" {
  vpc_id = aws_vpc.platform.id
  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.platform.id
  }
}
resource "aws_route_table_association" "node" {
  route_table_id = aws_route_table.platform.id
  subnet_id      = aws_subnet.node.id
}
resource "aws_security_group" "node" {
  name        = "identity-outbound"
  description = "No inbound access. Outbound for SSM, registry pulls, mail and Cloudflare."
  vpc_id      = aws_vpc.platform.id
  ingress     = []
  egress {
    protocol    = "-1"
    from_port   = 0
    to_port     = 0
    cidr_blocks = ["0.0.0.0/0"]
  }
}
resource "aws_instance" "identity" {
  depends_on                  = [aws_route_table_association.node]
  ami                         = data.aws_ami.linux.id
  instance_type               = "t3.xlarge"
  associate_public_ip_address = true
  subnet_id                   = aws_subnet.node.id
  vpc_security_group_ids      = [aws_security_group.node.id]
  iam_instance_profile        = var.instance_profile
  user_data                   = file("${path.module}/node.sh")
  user_data_replace_on_change = true
  disable_api_termination     = true
  tags                        = { Name = "identity-pilot" }
  credit_specification { cpu_credits = "standard" }
  metadata_options {
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }
  root_block_device {
    volume_type           = "gp3"
    volume_size           = 60
    encrypted             = true
    delete_on_termination = false
  }
  lifecycle {
    prevent_destroy = true
    precondition {
      condition     = var.infrastructure_account != var.management_account && can(regex("^[0-9]{12}$", var.management_account))
      error_message = "Never host the identity node in management."
    }
  }
}
output "node_id" { value = aws_instance.identity.id }
