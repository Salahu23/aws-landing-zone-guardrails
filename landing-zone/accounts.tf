# Accounts created by AWS at setup, now managed here.
# Emails come from terraform.tfvars (never committed).

variable "identity_admin_email" {
  type      = string
  sensitive = true
}

variable "member_account_email" {
  type      = string
  sensitive = true
}

resource "aws_organizations_account" "identity_admin" {
  name      = "salah-cloud-lab Identity Delegated Admin"
  email     = var.identity_admin_email
  parent_id = aws_organizations_organizational_unit.security.id

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_organizations_account" "member" {
  name      = "salah-management"
  email     = var.member_account_email
  parent_id = aws_organizations_organizational_unit.workloads_nonprod.id

  lifecycle {
    prevent_destroy = true
  }
}