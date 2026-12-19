#####################################################################################
# Cross-Account Module — domain side
#
# Shares a SageMaker Unified Studio domain with one or more child AWS accounts
# through AWS RAM. Run it once, with the domain account's provider.
#
# Each child account then runs modules/cross-account-child with its own provider.
#####################################################################################

data "aws_caller_identity" "current" {}

data "aws_datazone_domain" "this" {
  id = var.domain_id
}

######################################
# RAM share of the domain
######################################

resource "aws_ram_resource_share" "domain" {
  name = "DataZone-${data.aws_datazone_domain.this.name}-${data.aws_datazone_domain.this.id}"

  # Inside one AWS Organization (with RAM sharing turned on) the share stays inside
  # the Organization and is accepted automatically. Outside one, it must allow
  # principals from other accounts, and each child accepts it.
  allow_external_principals = !var.using_organizations

  permission_arns = [
    "arn:aws:ram::aws:permission/AWSRAMPermissionsAmazonDatazoneDomainExtendedServiceAccess"
  ]

  tags = var.tags
}

resource "aws_ram_resource_association" "domain" {
  resource_arn       = data.aws_datazone_domain.this.arn
  resource_share_arn = aws_ram_resource_share.domain.arn
}

resource "aws_ram_principal_association" "child" {
  for_each = toset(var.child_account_ids)

  principal          = each.value
  resource_share_arn = aws_ram_resource_share.domain.arn
}
