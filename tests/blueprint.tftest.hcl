#####################################################################################
# Singular Blueprint Module Tests
# All tests use command = plan with mock providers — no AWS credentials are needed
# and nothing is created in any AWS account.
#####################################################################################

mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111111111111"
    }
  }

  mock_data "aws_region" {
    defaults = {
      id     = "us-east-1"
      region = "us-east-1"
    }
  }

  mock_data "aws_datazone_domain" {
    defaults = {
      root_domain_unit_id = "root-unit-123"
    }
  }

  mock_data "aws_datazone_environment_blueprint" {
    defaults = {
      id = "mock-bp-id"
    }
  }

  # Default: the bootstrap roles already exist and are found by name
  mock_data "aws_iam_roles" {
    defaults = {
      arns  = ["arn:aws:iam::111111111111:role/MockBootstrapRole"]
      names = ["MockBootstrapRole"]
    }
  }

  mock_data "aws_subnet" {
    defaults = {
      vpc_id = "vpc-abc123"
    }
  }
}

mock_provider "awscc" {}
mock_provider "time" {}

variables {
  domain_id = "dzd-test123456"
}

#####################################################################################
# Scenario 1: Blueprint WITH regional parameters (e.g. DataLake)
#####################################################################################

run "blueprint_with_regional_params" {
  command = plan

  module {
    source = "./modules/blueprint"
  }

  variables {
    blueprint_name = "DataLake"
    regional_parameters = {
      us-east-1 = {
        vpc_id     = "vpc-abc123"
        subnet_ids = ["subnet-abc123", "subnet-def456"]
        s3_uri     = "s3://test-bucket-123"
      }
    }
  }

  assert {
    condition     = aws_datazone_environment_blueprint_configuration.this.domain_id == "dzd-test123456"
    error_message = "Blueprint config should use the provided domain_id"
  }

  assert {
    condition     = aws_datazone_environment_blueprint_configuration.this.environment_blueprint_id == "mock-bp-id"
    error_message = "Blueprint ID should be resolved by name lookup"
  }

  assert {
    condition     = aws_datazone_environment_blueprint_configuration.this.regional_parameters["us-east-1"]["Subnets"] == "subnet-abc123,subnet-def456"
    error_message = "Subnets should be joined into one comma-separated value"
  }

  assert {
    condition     = aws_datazone_environment_blueprint_configuration.this.regional_parameters["us-east-1"]["S3Location"] == "s3://test-bucket-123"
    error_message = "S3Location should come from s3_uri"
  }

  assert {
    condition     = length(data.aws_subnet.validation) == 2
    error_message = "Each subnet should be checked against the VPC"
  }

  assert {
    condition     = tolist(output.enabled_regions) == tolist(["us-east-1"])
    error_message = "Enabled regions should be the regional_parameters keys"
  }

  assert {
    condition     = length(awscc_datazone_policy_grant.this) == 1
    error_message = "One policy grant should be created for the root domain unit"
  }

  assert {
    condition     = awscc_datazone_policy_grant.this[0].principal.project.project_grant_filter.domain_unit_filter.domain_unit == "root-unit-123"
    error_message = "Policy grant should target the root domain unit by default"
  }

  assert {
    condition     = output.entity_id == "111111111111:mock-bp-id"
    error_message = "entity_id should be <account>:<blueprint id>"
  }

  assert {
    condition     = output.provisioning_role_source == "data_lookup" && output.manage_access_role_source == "data_lookup"
    error_message = "Roles should be resolved by name lookup when no ARNs are passed"
  }
}

#####################################################################################
# Scenario 2: Blueprint WITHOUT regional parameters (e.g. QuickSight)
#####################################################################################

run "blueprint_without_regional_params" {
  command = plan

  module {
    source = "./modules/blueprint"
  }

  variables {
    blueprint_name = "QuickSight"
  }

  assert {
    condition     = aws_datazone_environment_blueprint_configuration.this.regional_parameters == null
    error_message = "Regional parameters should be null when none are given"
  }

  assert {
    condition     = length(data.aws_subnet.validation) == 0
    error_message = "No subnet validation should run without regional parameters"
  }

  assert {
    condition     = tolist(output.enabled_regions) == tolist(["us-east-1"])
    error_message = "Enabled regions should default to the provider region"
  }

  assert {
    condition     = output.blueprint_name == "QuickSight"
    error_message = "Output blueprint_name should match input"
  }
}

#####################################################################################
# Scenario 3: User provides existing IAM roles
#####################################################################################

run "blueprint_user_provides_roles" {
  command = plan

  module {
    source = "./modules/blueprint"
  }

  variables {
    blueprint_name         = "RedshiftServerless"
    manage_access_role_arn = "arn:aws:iam::123456789012:role/MyManageAccess"
    provisioning_role_arn  = "arn:aws:iam::123456789012:role/MyProvisioning"
  }

  assert {
    condition     = aws_datazone_environment_blueprint_configuration.this.manage_access_role_arn == "arn:aws:iam::123456789012:role/MyManageAccess"
    error_message = "Blueprint config should use the given ManageAccess role"
  }

  assert {
    condition     = aws_datazone_environment_blueprint_configuration.this.provisioning_role_arn == "arn:aws:iam::123456789012:role/MyProvisioning"
    error_message = "Blueprint config should use the given Provisioning role"
  }

  assert {
    condition     = output.provisioning_role_source == "variable" && output.manage_access_role_source == "variable"
    error_message = "Role source outputs should report 'variable'"
  }
}

#####################################################################################
# Scenario 4: Multiple regions
#####################################################################################

run "blueprint_multiple_regions" {
  command = plan

  module {
    source = "./modules/blueprint"
  }

  variables {
    blueprint_name = "EmrServerless"
    regional_parameters = {
      us-east-1 = {
        vpc_id     = "vpc-abc123"
        subnet_ids = ["subnet-abc123"]
        s3_uri     = "s3://test-bucket-123"
      }
      us-west-2 = {
        vpc_id     = "vpc-abc123"
        subnet_ids = ["subnet-west123"]
        s3_uri     = "s3://test-bucket-west"
      }
    }
  }

  assert {
    condition     = length(output.enabled_regions) == 2
    error_message = "Should have 2 enabled regions"
  }

  assert {
    condition     = contains(output.enabled_regions, "us-east-1") && contains(output.enabled_regions, "us-west-2")
    error_message = "Enabled regions should contain us-east-1 and us-west-2"
  }
}

#####################################################################################
# Scenario 5: Subnet is not in the given VPC — plan must fail
#####################################################################################

run "blueprint_subnet_wrong_vpc" {
  command = plan

  module {
    source = "./modules/blueprint"
  }

  override_data {
    target = data.aws_subnet.validation
    values = { vpc_id = "vpc-other999" }
  }

  variables {
    blueprint_name = "DataLake"
    regional_parameters = {
      us-east-1 = {
        vpc_id     = "vpc-abc123"
        subnet_ids = ["subnet-abc123"]
        s3_uri     = "s3://test-bucket-123"
      }
    }
  }

  expect_failures = [terraform_data.subnet_vpc_validation]
}

#####################################################################################
# Scenario 6: Bootstrap roles missing and no ARNs passed — plan must fail
#####################################################################################

run "blueprint_roles_missing" {
  command = plan

  module {
    source = "./modules/blueprint"
  }

  override_data {
    target = data.aws_iam_roles.provisioning_role
    values = { arns = [], names = [] }
  }

  override_data {
    target = data.aws_iam_roles.manage_access_role
    values = { arns = [], names = [] }
  }

  variables {
    blueprint_name = "DataLake"
  }

  expect_failures = [
    terraform_data.provisioning_role_validation,
    terraform_data.manage_access_role_validation,
  ]
}

#####################################################################################
# Scenario 7: Child (associated) account — multi-account setup
# The module runs with the child account's provider. The blueprint ID is passed in
# (looked up in the domain account) and domain units are given explicitly, so no
# domain-account lookups run. The child account creates its own policy grants.
#####################################################################################

run "blueprint_child_account" {
  command = plan

  module {
    source = "./modules/blueprint"
  }

  variables {
    blueprint_name           = "DataLake"
    domain_account_id        = "999999999999"
    skip_blueprint_lookup    = true
    environment_blueprint_id = "domain-acct-bp-id"
    domain_unit_ids          = ["unit-a", "unit-b"]
    skip_subnet_validation   = true
    regional_parameters = {
      us-east-1 = {
        vpc_id     = "vpc-abc123"
        subnet_ids = ["subnet-abc123"]
        s3_uri     = "s3://child-bucket-123"
      }
    }
  }

  assert {
    condition     = length(data.aws_datazone_environment_blueprint.this) == 0
    error_message = "Blueprint lookup should be skipped when an ID is passed"
  }

  assert {
    condition     = length(data.aws_datazone_domain.main) == 0
    error_message = "Domain lookup should be skipped when domain units are passed"
  }

  assert {
    condition     = length(data.aws_subnet.validation) == 0
    error_message = "Subnet lookups should be skipped"
  }

  assert {
    condition     = aws_datazone_environment_blueprint_configuration.this.environment_blueprint_id == "domain-acct-bp-id"
    error_message = "Blueprint config should use the passed blueprint ID"
  }

  assert {
    condition     = length(awscc_datazone_policy_grant.this) == 2
    error_message = "One policy grant per domain unit"
  }

  assert {
    condition     = awscc_datazone_policy_grant.this[1].principal.project.project_grant_filter.domain_unit_filter.domain_unit == "unit-b"
    error_message = "Policy grants should target the given domain units"
  }

  assert {
    condition     = output.entity_id == "111111111111:domain-acct-bp-id"
    error_message = "entity_id should use the child account, not the domain account"
  }
}

#####################################################################################
# Scenario 8: Policy grant turned off
#####################################################################################

run "blueprint_no_policy_grant" {
  command = plan

  module {
    source = "./modules/blueprint"
  }

  variables {
    blueprint_name      = "QuickSight"
    create_policy_grant = false
  }

  assert {
    condition     = length(awscc_datazone_policy_grant.this) == 0
    error_message = "No policy grant should be created"
  }

  assert {
    condition     = length(time_sleep.blueprint_propagation) == 0
    error_message = "No propagation wait should be created without a grant"
  }
}
