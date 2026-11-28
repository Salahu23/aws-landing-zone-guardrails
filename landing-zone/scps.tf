# Preventive controls: Service Control Policies.
# SCPs only cap permissions. FullAWSAccess stays attached and grants the rest.

variable "approved_regions" {
  type    = list(string)
  default = ["us-east-1", "us-west-2"]
}

locals {
  scp_targets = {
    workloads = aws_organizations_organizational_unit.workloads.id
    sandbox   = aws_organizations_organizational_unit.sandbox.id
  }
}

# SCP 1: data residency. Deny regional actions outside approved regions.
# Global services are exempt. Compare this list with AWS's "Example SCPs" page.
resource "aws_organizations_policy" "deny_unapproved_regions" {
  name        = "deny-unapproved-regions"
  description = "Data residency: deny actions outside approved regions"
  type        = "SERVICE_CONTROL_POLICY"
  content = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid    = "DenyOutsideApprovedRegions"
      Effect = "Deny"
      NotAction = [
        "acm:*", "aws-marketplace:*", "aws-marketplace-management:*", "aws-portal:*",
        "budgets:*", "ce:*", "cloudfront:*", "config:*", "cur:*", "directconnect:*",
        "ec2:DescribeRegions", "ec2:DescribeTransitGateways", "ec2:DescribeVpnGateways",
        "fms:*", "globalaccelerator:*", "health:*", "iam:*", "importexport:*", "kms:*",
        "networkmanager:*", "organizations:*", "pricing:*", "route53:*", "route53domains:*",
        "s3:GetAccountPublic*", "s3:ListAllMyBuckets", "s3:PutAccountPublic*",
        "shield:*", "sts:*", "support:*", "trustedadvisor:*",
        "waf:*", "waf-regional:*", "wafv2:*", "wellarchitected:*"
      ]
      Resource = "*"
      Condition = {
        StringNotEquals = { "aws:RequestedRegion" = var.approved_regions }
      }
    }]
  })
}

# SCP 2: segregation of duties. Member-account root users can't act.
resource "aws_organizations_policy" "deny_root_user" {
  name        = "deny-root-user"
  description = "Segregation of duties: deny all actions by member-account root users"
  type        = "SERVICE_CONTROL_POLICY"
  content = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid      = "DenyRootUser"
      Effect   = "Deny"
      Action   = "*"
      Resource = "*"
      Condition = {
        StringLike = { "aws:PrincipalArn" = "arn:aws:iam::*:root" }
      }
    }]
  })
}

# SCP 3: data exposure prevention. Account-level Block Public Access
# stays on, and nobody can turn it off (this action also covers deleting it).
resource "aws_organizations_policy" "deny_s3_public" {
  name        = "deny-s3-public-access-changes"
  description = "Data exposure prevention: account-level S3 Block Public Access can't be changed"
  type        = "SERVICE_CONTROL_POLICY"
  content = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid      = "DenyChangingAccountBlockPublicAccess"
      Effect   = "Deny"
      Action   = ["s3:PutAccountPublicAccessBlock"]
      Resource = "*"
    }]
  })
}

resource "aws_organizations_policy_attachment" "deny_unapproved_regions" {
  for_each  = local.scp_targets
  policy_id = aws_organizations_policy.deny_unapproved_regions.id
  target_id = each.value
}

resource "aws_organizations_policy_attachment" "deny_root_user" {
  for_each  = local.scp_targets
  policy_id = aws_organizations_policy.deny_root_user.id
  target_id = each.value
}

resource "aws_organizations_policy_attachment" "deny_s3_public" {
  for_each  = local.scp_targets
  policy_id = aws_organizations_policy.deny_s3_public.id
  target_id = each.value
}