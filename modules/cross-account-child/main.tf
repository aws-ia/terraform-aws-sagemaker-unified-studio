#####################################################################################
# Cross-Account Module — child side
#
# Prepares one child AWS account to use a SageMaker Unified Studio domain that
# was shared with it by modules/cross-account-domain. Run it once per child
# account, with that account's provider.
#
# It accepts the share (when outside an AWS Organization), creates the
# Provisioning and ManageAccess IAM roles that trust the domain account, and
# waits for the share to reach this account.
#####################################################################################

data "aws_region" "current" {}

locals {
  # RAM share ARN: arn:<partition>:ram:<region>:<account>:resource-share/<id>
  share_region = split(":", var.resource_share_arn)[3]
}

######################################
# Region check
######################################

# DataZone cross-account use needs both accounts in the same region.
resource "terraform_data" "region_check" {
  lifecycle {
    precondition {
      condition     = data.aws_region.current.region == local.share_region
      error_message = "This child account's provider uses region ${data.aws_region.current.region}, but the domain is shared from ${local.share_region}. Use the same region for both."
    }
  }
}

######################################
# Accept the share
######################################

# Inside one AWS Organization with RAM sharing on, the share is accepted
# automatically and this is skipped.
resource "aws_ram_resource_share_accepter" "this" {
  count     = var.using_organizations ? 0 : 1
  share_arn = var.resource_share_arn

  depends_on = [terraform_data.region_check]
}

######################################
# IAM roles for blueprints
######################################

# No depends_on here on purpose: the roles do not need the share, and a
# module-level depends_on makes Terraform defer the bootstrap's own lookups
# whenever anything upstream changes, which then plans a replacement of the roles.
module "bootstrap" {
  source = "../blueprint-bootstrap"

  domain_id         = var.domain_id
  domain_account_id = var.domain_account_id
  tags              = var.tags
}

######################################
# Wait for the share to reach this account
######################################

# Right after the share is created or accepted, DataZone calls made as this
# account can fail with "Unauthorized" for a short time. The outputs wait for
# this, so anything that uses them runs after the share has arrived.
resource "time_sleep" "share_propagation" {
  create_duration = "60s"

  triggers = {
    resource_share_arn = var.resource_share_arn
  }

  depends_on = [aws_ram_resource_share_accepter.this]
}
