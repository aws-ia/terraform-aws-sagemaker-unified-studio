#####################################################################################
# SageMaker Unified Studio — Multi-Account Deployment Example
#
# Architecture:
#   Account A (Domain)   — SMUS domain, Tooling blueprint, project profiles, projects
#   Account B (Producer) — Delegated blueprints: DataLake, LakehouseCatalog,
#                          RedshiftServerless, EmrServerless, EmrOnEc2, Workflows
#   Account C (Consumer) — Delegated blueprints: DataLake, LakehouseCatalog,
#                          Workflows, MLExperiments
#
# Use enable_account_b / enable_account_c flags to deploy incrementally.
# For example, to test only Domain + Producer:
#   enable_account_b = true
#   enable_account_c = false
#####################################################################################

#####################################################################################
# Providers — one per account, using AWS CLI profiles
#
# Configure your ~/.aws/config with profiles for each account, e.g.:
#
#   [profile domain-account]
#   sso_start_url = https://my-org.awsapps.com/start
#   sso_account_id = 111111111111
#   sso_role_name = AdministratorAccess
#   region = us-east-1
#
#   [profile producer-account]
#   sso_start_url = https://my-org.awsapps.com/start
#   sso_account_id = 222222222222
#   sso_role_name = AdministratorAccess
#   region = us-east-1
#
#   [profile consumer-account]
#   ...
#
# Then set the profile names in your terraform.tfvars:
#   aws_profile_account_a = "domain-account"
#   aws_profile_account_b = "producer-account"
#   aws_profile_account_c = "consumer-account"
#####################################################################################

# Account A — Domain account (always required)
provider "aws" {
  alias   = "account_a"
  region  = var.aws_region
  profile = var.aws_profile_account_a
  default_tags {
    tags = merge(var.tags, {
      Project   = "SMUS-Multi-Account"
      ManagedBy = "Terraform"
      Account   = "domain"
    })
  }
}

provider "awscc" {
  alias   = "account_a"
  region  = var.aws_region
  profile = var.aws_profile_account_a
}

# Account B — Producer account
provider "aws" {
  alias   = "account_b"
  region  = var.aws_region
  profile = var.aws_profile_account_b
  default_tags {
    tags = merge(var.tags, {
      Project   = "SMUS-Multi-Account"
      ManagedBy = "Terraform"
      Account   = "producer"
    })
  }
}

provider "awscc" {
  alias   = "account_b"
  region  = var.aws_region
  profile = var.aws_profile_account_b
}

# Account C — Consumer account
provider "aws" {
  alias   = "account_c"
  region  = var.aws_region
  profile = var.aws_profile_account_c
  default_tags {
    tags = merge(var.tags, {
      Project   = "SMUS-Multi-Account"
      ManagedBy = "Terraform"
      Account   = "consumer"
    })
  }
}

provider "awscc" {
  alias   = "account_c"
  region  = var.aws_region
  profile = var.aws_profile_account_c
}

#####################################################################################
# VPCs
# Account A: use existing SageMaker VPC (already created by console wizard)
# Account B/C: create new VPCs matching the SMUS wizard layout
#####################################################################################

# Look up existing SMUS VPC in Account A
data "aws_vpc" "account_a" {
  provider = aws.account_a

  filter {
    name   = "tag:Name"
    values = ["SageMakerUnifiedStudioVPC"]
  }
}

data "aws_subnets" "account_a_private" {
  provider = aws.account_a

  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.account_a.id]
  }
  filter {
    name   = "tag:Name"
    values = ["SageMakerUnifiedStudioPrivateSubnet*"]
  }
}

module "vpc_account_b" {
  count  = var.enable_account_b ? 1 : 0
  source = "./modules/multi-account-vpc-example"
  providers = {
    aws = aws.account_b
  }

  name_prefix = "SageMakerUnifiedStudio"
  tags        = var.tags
}

module "vpc_account_c" {
  count  = var.enable_account_c ? 1 : 0
  source = "./modules/multi-account-vpc-example"
  providers = {
    aws = aws.account_c
  }

  name_prefix = "SageMakerUnifiedStudio"
  tags        = var.tags
}

#####################################################################################
# Phase 1: Domain + Tooling in Account A (always deployed)
#####################################################################################

locals {
  # Domain ID without the "dzd-" / "dzd_" prefix. Added to per-account bucket
  # names so several domains can share the same child accounts.
  domain_suffix = replace(module.domain.domain_id, "/^dzd[-_]/", "")
}

module "domain" {
  source = "../.."
  providers = {
    aws    = aws.account_a
    awscc  = awscc.account_a
    random = random
  }

  domain_name = var.domain_name
  description = "Multi-account SMUS domain with producer and consumer projects"
  vpc_id      = data.aws_vpc.account_a.id
  subnet_ids  = data.aws_subnets.account_a_private.ids
  enable_sso  = var.enable_sso

  tags = var.tags
}

#####################################################################################
# Per-Account S3 Buckets
# Each associated account gets its own sagemaker-studio bucket, matching the
# layout the SMUS console wizard creates. The Tooling blueprint in each account
# references its local bucket, avoiding cross-account S3 access entirely.
#####################################################################################

resource "aws_s3_bucket" "account_b" {
  #checkov:skip=CKV2_AWS_61:Lifecycle configuration not required for tooling storage
  #checkov:skip=CKV2_AWS_62:Event notifications not required for tooling storage
  #checkov:skip=CKV_AWS_144:Cross-region replication not required for tooling storage
  #checkov:skip=CKV_AWS_145:The example uses SSE-S3 (AES256); use a customer-managed KMS key in production
  provider = aws.account_b
  count    = var.enable_account_b ? 1 : 0
  bucket   = "sagemaker-studio-${var.account_b_id}-${var.aws_region}-${local.domain_suffix}"

  tags = merge(var.tags, {
    Purpose = "SageMaker Unified Studio Domain Storage"
  })
}

#tfsec:ignore:aws-s3-encryption-customer-key
resource "aws_s3_bucket_server_side_encryption_configuration" "account_b" {
  provider = aws.account_b
  count    = var.enable_account_b ? 1 : 0
  bucket   = aws_s3_bucket.account_b[0].id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_versioning" "account_b" {
  provider = aws.account_b
  count    = var.enable_account_b ? 1 : 0
  bucket   = aws_s3_bucket.account_b[0].id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_public_access_block" "account_b" {
  provider                = aws.account_b
  count                   = var.enable_account_b ? 1 : 0
  bucket                  = aws_s3_bucket.account_b[0].id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

#####################################################################################
# Share the domain with the child accounts (runs once, in Account A)
#####################################################################################

module "cross_account_domain" {
  count  = length(local.child_account_ids) > 0 ? 1 : 0
  source = "../../modules/cross-account-domain"
  providers = {
    aws = aws.account_a
  }

  domain_id           = module.domain.domain_id
  child_account_ids   = local.child_account_ids
  using_organizations = var.using_organizations
  tags                = var.tags
}

locals {
  child_account_ids = concat(
    var.enable_account_b ? [var.account_b_id] : [],
    var.enable_account_c ? [var.account_c_id] : [],
  )
}

#####################################################################################
# Phase 2: Account B — Producer (gated by enable_account_b)
#####################################################################################

# Account B: accept the share (unless in the same AWS Organization), create the
# Provisioning / ManageAccess roles that trust Account A, and wait for the share.
module "cross_account_child_b" {
  count  = var.enable_account_b ? 1 : 0
  source = "../../modules/cross-account-child"
  providers = {
    aws = aws.account_b
  }

  domain_id           = module.domain.domain_id
  domain_account_id   = module.cross_account_domain[0].domain_account_id
  resource_share_arn  = module.cross_account_domain[0].resource_share_arn
  using_organizations = var.using_organizations
  tags                = var.tags
}

# Configure blueprints in Account B (including Tooling — required for ON_CREATE blueprints)
locals {
  account_b_blueprints = var.enable_account_b ? {
    data_lake = { blueprint_name = "DataLake" }
  } : {}

  # Tooling is kept separate so it is always configured before other blueprints
  account_b_tooling = var.enable_account_b ? {
    tooling = { blueprint_name = "Tooling" }
  } : {}

  account_b_regional_params = var.enable_account_b ? {
    (var.aws_region) = {
      vpc_id     = module.vpc_account_b[0].vpc_id
      subnet_ids = module.vpc_account_b[0].private_subnet_ids
      s3_uri     = "s3://${aws_s3_bucket.account_b[0].id}"
    }
  } : {}
}

# Tooling blueprint in Account B
module "tooling_blueprint_account_b" {
  source   = "../../modules/blueprint"
  for_each = local.account_b_tooling
  providers = {
    aws   = aws.account_b
    awscc = awscc.account_b
  }

  # From the cross-account module, so the lookups wait until the domain is shared here
  domain_id      = module.cross_account_child_b[0].domain_id
  blueprint_name = "Tooling"

  regional_parameters = local.account_b_regional_params

  global_parameters = {}

  manage_access_role_arn = module.cross_account_child_b[0].manage_access_role_arn
  provisioning_role_arn  = module.cross_account_child_b[0].provisioning_role_arn

  tags = var.tags

}

module "blueprints_account_b" {
  source   = "../../modules/blueprint"
  for_each = local.account_b_blueprints
  providers = {
    aws   = aws.account_b
    awscc = awscc.account_b
  }

  # From the cross-account module, so the lookups wait until the domain is shared here
  domain_id      = module.cross_account_child_b[0].domain_id
  blueprint_name = each.value.blueprint_name

  regional_parameters = local.account_b_regional_params

  manage_access_role_arn = module.cross_account_child_b[0].manage_access_role_arn
  provisioning_role_arn  = module.cross_account_child_b[0].provisioning_role_arn

  tags = var.tags

}

# Producer project profile
module "producer_profile" {
  count  = var.enable_account_b ? 1 : 0
  source = "../../modules/project-profile"
  providers = {
    aws   = aws.account_a
    awscc = awscc.account_a
  }

  domain_id   = module.domain.domain_id
  name        = "Producer - DataLake"
  description = "Minimal DataLake (Glue + Athena) in Account B"

  blueprints = {
    "Tooling" = {
      blueprint  = "Tooling"
      account_id = var.account_b_id
    }
    "DataLake" = {
      blueprint       = "DataLake"
      account_id      = var.account_b_id
      deployment_mode = "ON_CREATE"
    }
  }

  # Waits for the blueprint modules in account B (Tooling and DataLake)
  blueprint_dependencies = concat(
    [for k, bp in module.tooling_blueprint_account_b : bp.entity_id],
    [for k, bp in module.blueprints_account_b : bp.entity_id],
  )
}

#####################################################################################
# Phase 3: Account C — Consumer (gated by enable_account_c)
#####################################################################################

# Account C: accept the share (unless in the same AWS Organization), create the
# Provisioning / ManageAccess roles that trust Account A, and wait for the share.
module "cross_account_child_c" {
  count  = var.enable_account_c ? 1 : 0
  source = "../../modules/cross-account-child"
  providers = {
    aws = aws.account_c
  }

  domain_id           = module.domain.domain_id
  domain_account_id   = module.cross_account_domain[0].domain_account_id
  resource_share_arn  = module.cross_account_domain[0].resource_share_arn
  using_organizations = var.using_organizations
  tags                = var.tags
}

resource "aws_s3_bucket" "account_c" {
  #checkov:skip=CKV2_AWS_61:Lifecycle configuration not required for tooling storage
  #checkov:skip=CKV2_AWS_62:Event notifications not required for tooling storage
  #checkov:skip=CKV_AWS_144:Cross-region replication not required for tooling storage
  #checkov:skip=CKV_AWS_145:The example uses SSE-S3 (AES256); use a customer-managed KMS key in production
  provider = aws.account_c
  count    = var.enable_account_c ? 1 : 0
  bucket   = "sagemaker-studio-${var.account_c_id}-${var.aws_region}-${local.domain_suffix}"

  tags = merge(var.tags, {
    Purpose = "SageMaker Unified Studio Domain Storage"
  })
}

#tfsec:ignore:aws-s3-encryption-customer-key
resource "aws_s3_bucket_server_side_encryption_configuration" "account_c" {
  provider = aws.account_c
  count    = var.enable_account_c ? 1 : 0
  bucket   = aws_s3_bucket.account_c[0].id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_versioning" "account_c" {
  provider = aws.account_c
  count    = var.enable_account_c ? 1 : 0
  bucket   = aws_s3_bucket.account_c[0].id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_public_access_block" "account_c" {
  provider                = aws.account_c
  count                   = var.enable_account_c ? 1 : 0
  bucket                  = aws_s3_bucket.account_c[0].id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

locals {
  account_c_blueprints = var.enable_account_c ? {
    data_lake = { blueprint_name = "DataLake" }
  } : {}

  account_c_tooling = var.enable_account_c ? {
    tooling = { blueprint_name = "Tooling" }
  } : {}

  account_c_regional_params = var.enable_account_c ? {
    (var.aws_region) = {
      vpc_id     = module.vpc_account_c[0].vpc_id
      subnet_ids = module.vpc_account_c[0].private_subnet_ids
      s3_uri     = "s3://${aws_s3_bucket.account_c[0].id}"
    }
  } : {}
}

# Tooling blueprint in Account C
module "tooling_blueprint_account_c" {
  source   = "../../modules/blueprint"
  for_each = local.account_c_tooling
  providers = {
    aws   = aws.account_c
    awscc = awscc.account_c
  }

  # From the cross-account module, so the lookups wait until the domain is shared here
  domain_id      = module.cross_account_child_c[0].domain_id
  blueprint_name = "Tooling"

  regional_parameters = local.account_c_regional_params

  global_parameters = {}

  manage_access_role_arn = module.cross_account_child_c[0].manage_access_role_arn
  provisioning_role_arn  = module.cross_account_child_c[0].provisioning_role_arn

  tags = var.tags

}

module "blueprints_account_c" {
  source   = "../../modules/blueprint"
  for_each = local.account_c_blueprints
  providers = {
    aws   = aws.account_c
    awscc = awscc.account_c
  }

  # From the cross-account module, so the lookups wait until the domain is shared here
  domain_id      = module.cross_account_child_c[0].domain_id
  blueprint_name = each.value.blueprint_name

  regional_parameters = local.account_c_regional_params

  manage_access_role_arn = module.cross_account_child_c[0].manage_access_role_arn
  provisioning_role_arn  = module.cross_account_child_c[0].provisioning_role_arn

  tags = var.tags

}

module "consumer_profile" {
  count  = var.enable_account_c ? 1 : 0
  source = "../../modules/project-profile"
  providers = {
    aws   = aws.account_a
    awscc = awscc.account_a
  }

  domain_id   = module.domain.domain_id
  name        = "Consumer - DataLake"
  description = "Minimal DataLake (Glue + Athena) in Account C"

  blueprints = {
    "Tooling" = {
      blueprint  = "Tooling"
      account_id = var.account_c_id
    }
    "DataLake" = {
      blueprint       = "DataLake"
      account_id      = var.account_c_id
      deployment_mode = "ON_CREATE"
    }
  }

  # Waits for the blueprint modules in account C (Tooling and DataLake)
  blueprint_dependencies = concat(
    [for k, bp in module.tooling_blueprint_account_c : bp.entity_id],
    [for k, bp in module.blueprints_account_c : bp.entity_id],
  )
}

#####################################################################################
# Phase 4: Projects + Access Grants
#####################################################################################

locals {
  # Collect all available profile IDs
  all_profile_ids = concat(
    [for p in module.producer_profile : p.project_profile_id],
    [for p in module.consumer_profile : p.project_profile_id],
  )
}

module "project_grants" {
  count  = length(local.all_profile_ids) > 0 ? 1 : 0
  source = "../../modules/policy-grant-create-project"
  providers = {
    aws   = aws.account_a
    awscc = awscc.account_a
  }

  domain_id           = module.domain.domain_id
  domain_unit_id      = module.domain.domain_root_unit_id
  project_profile_ids = local.all_profile_ids
  all_users           = true

  depends_on = [module.producer_profile, module.consumer_profile]
}

resource "random_id" "project_suffix" {
  byte_length = 3
}

module "producer_project" {
  count  = var.enable_account_b ? 1 : 0
  source = "../../modules/project"
  providers = {
    aws   = aws.account_a
    awscc = awscc.account_a
  }

  domain_id           = module.domain.domain_id
  project_name        = "data-producer-${random_id.project_suffix.hex}"
  project_description = "Producer project — data engineering workloads in Account B"
  project_profile_id  = module.producer_profile[0].project_profile_id

  depends_on = [module.project_grants]
}

module "consumer_project" {
  count  = var.enable_account_c ? 1 : 0
  source = "../../modules/project"
  providers = {
    aws   = aws.account_a
    awscc = awscc.account_a
  }

  domain_id           = module.domain.domain_id
  project_name        = "ml-consumer-${random_id.project_suffix.hex}"
  project_description = "Consumer project — ML and analytics workloads in Account C"
  project_profile_id  = module.consumer_profile[0].project_profile_id

  depends_on = [module.project_grants]
}

#####################################################################################
# Project membership
# Projects no longer take a user list. SSO users are registered as domain user
# profiles, then added as PROJECT_OWNER through the project-membership module.
#####################################################################################

resource "aws_datazone_user_profile" "producer_users" {
  provider          = aws.account_a
  for_each          = var.enable_account_b ? toset(var.producer_users) : toset([])
  domain_identifier = module.domain.domain_id
  user_identifier   = each.key
  user_type         = "SSO_USER"
}

resource "aws_datazone_user_profile" "consumer_users" {
  provider          = aws.account_a
  for_each          = var.enable_account_c ? toset(var.consumer_users) : toset([])
  domain_identifier = module.domain.domain_id
  user_identifier   = each.key
  user_type         = "SSO_USER"
}

module "producer_membership" {
  count  = var.enable_account_b && length(var.producer_users) > 0 ? 1 : 0
  source = "../../modules/project-membership"
  providers = {
    aws   = aws.account_a
    awscc = awscc.account_a
  }

  domain_id      = module.domain.domain_id
  project_id     = module.producer_project[0].project_id
  project_owners = { sso_users = var.producer_users }

  depends_on = [aws_datazone_user_profile.producer_users]
}

module "consumer_membership" {
  count  = var.enable_account_c && length(var.consumer_users) > 0 ? 1 : 0
  source = "../../modules/project-membership"
  providers = {
    aws   = aws.account_a
    awscc = awscc.account_a
  }

  domain_id      = module.domain.domain_id
  project_id     = module.consumer_project[0].project_id
  project_owners = { sso_users = var.consumer_users }

  depends_on = [aws_datazone_user_profile.consumer_users]
}
