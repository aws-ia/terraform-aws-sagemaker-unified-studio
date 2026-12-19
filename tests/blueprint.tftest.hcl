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
# Scenario 7: Explicit domain units — one policy grant per unit
#####################################################################################

run "blueprint_explicit_domain_units" {
  command = plan

  module {
    source = "./modules/blueprint"
  }

  variables {
    blueprint_name  = "DataLake"
    domain_unit_ids = ["unit-a", "unit-b"]
    regional_parameters = {
      us-east-1 = {
        vpc_id     = "vpc-abc123"
        subnet_ids = ["subnet-abc123"]
        s3_uri     = "s3://test-bucket-123"
      }
    }
  }

  assert {
    condition     = length(awscc_datazone_policy_grant.this) == 2
    error_message = "One policy grant per domain unit"
  }

  assert {
    condition     = awscc_datazone_policy_grant.this[1].principal.project.project_grant_filter.domain_unit_filter.domain_unit == "unit-b"
    error_message = "Policy grants should target the given domain units"
  }
}

#####################################################################################
# Scenario 8: Subnet checks are keyed by position, not by subnet ID
# The keys must not depend on subnet IDs, because IDs of subnets created in the same
# run are unknown at plan time.
#####################################################################################

run "blueprint_subnet_check_keys" {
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
    condition     = toset(keys(data.aws_subnet.validation)) == toset(["us-east-1:0", "us-east-1:1"])
    error_message = "Subnet checks should be keyed region:position"
  }
}

#####################################################################################
# Scenario 9: Subnets created in the same run (IDs unknown at plan time)
# The plan must succeed. The subnet check then runs at apply time.
#####################################################################################

run "blueprint_subnets_created_in_same_run" {
  command = plan

  module {
    source = "./tests/fixtures/new_subnets"
  }

  assert {
    condition     = length(aws_subnet.private) == 2
    error_message = "The fixture should plan two new subnets"
  }
}
