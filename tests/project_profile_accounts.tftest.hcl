#####################################################################################
# Project Profile Module — account tests
# Plan-only with mock providers: no AWS credentials needed, nothing is created.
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
}

mock_provider "awscc" {
  mock_data "awscc_datazone_environment_blueprint_configuration" {
    defaults = {
      enabled_regions = ["us-east-1"]
    }
  }
}

variables {
  domain_id = "dzd-test123456"
}

#####################################################################################
# Scenario 1: Single account (default). Everything is built in the current account
# and every blueprint is checked.
#####################################################################################

run "profile_single_account" {
  command = plan

  module {
    source = "./modules/project-profile"
  }

  variables {
    name = "Single account"
    blueprints = {
      DataLake = { blueprint = "DataLake" }
    }
  }

  assert {
    condition     = toset(keys(data.awscc_datazone_environment_blueprint_configuration.this)) == toset(["Tooling", "DataLake"])
    error_message = "Tooling and DataLake are both built here, so both should be checked"
  }

  assert {
    condition     = alltrue([for c in awscc_datazone_project_profile.this.environment_configurations : c.aws_account.aws_account_id == "111111111111"])
    error_message = "Every environment should be built in the current account"
  }
}

#####################################################################################
# Scenario 2: The same blueprint in two child accounts, as two lines.
# Lines built in other accounts are not checked from here.
#####################################################################################

run "profile_same_blueprint_in_two_child_accounts" {
  command = plan

  module {
    source = "./modules/project-profile"
  }

  variables {
    name = "DataLake in B and C"
    blueprints = {
      "DataLake in B" = { blueprint = "DataLake", account_id = "222222222222" }
      "DataLake in C" = { blueprint = "DataLake", account_id = "333333333333" }
    }
  }

  assert {
    condition     = length(awscc_datazone_project_profile.this.environment_configurations) == 3
    error_message = "Tooling plus one line per account"
  }

  assert {
    condition     = awscc_datazone_project_profile.this.environment_configurations[1].aws_account.aws_account_id == "222222222222"
    error_message = "First DataLake line should be built in account B"
  }

  assert {
    condition     = awscc_datazone_project_profile.this.environment_configurations[2].aws_account.aws_account_id == "333333333333"
    error_message = "Second DataLake line should be built in account C"
  }

  assert {
    condition     = toset(keys(data.awscc_datazone_environment_blueprint_configuration.this)) == toset(["Tooling"])
    error_message = "Only Tooling is built here; the child-account lines must not be checked from this account"
  }
}

#####################################################################################
# Scenario 3: Tooling built in a child account, chosen with a Tooling entry
#####################################################################################

run "profile_tooling_in_child_account" {
  command = plan

  module {
    source = "./modules/project-profile"
  }

  variables {
    name = "Tooling in B"
    blueprints = {
      Tooling  = { blueprint = "Tooling", account_id = "222222222222" }
      DataLake = { blueprint = "DataLake", account_id = "222222222222" }
    }
  }

  assert {
    condition     = awscc_datazone_project_profile.this.environment_configurations[0].aws_account.aws_account_id == "222222222222"
    error_message = "Tooling should be built in account B"
  }

  assert {
    condition     = length(data.awscc_datazone_environment_blueprint_configuration.this) == 0
    error_message = "Nothing is built in this account, so nothing should be checked from here"
  }
}

#####################################################################################
# Scenario 4: A blueprint built in this account that is not configured — must fail
#####################################################################################

run "profile_blueprint_not_configured_here" {
  command = plan

  module {
    source = "./modules/project-profile"
  }

  override_data {
    target = data.awscc_datazone_environment_blueprint_configuration.this["DataLake"]
    values = { enabled_regions = [] }
  }

  variables {
    name = "Missing config"
    blueprints = {
      DataLake = { blueprint = "DataLake" }
    }
  }

  expect_failures = [awscc_datazone_project_profile.this]
}
