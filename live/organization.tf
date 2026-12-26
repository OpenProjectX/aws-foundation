# Import existing objects by ID only. Never create another organization.
resource "aws_organizations_organization" "existing" {
  feature_set = "ALL"
  lifecycle {
    prevent_destroy = true
    ignore_changes  = [aws_service_access_principals, enabled_policy_types]
  }
}
resource "aws_organizations_organizational_unit" "workloads" {
  name      = "OpenProjectX"
  parent_id = aws_organizations_organization.existing.roots[0].id
  lifecycle {
    prevent_destroy = true
  }
}
