#####################################################################################
# Cross-Account Module Tests (cross-account-domain and cross-account-child)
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
      id   = "dzd-test123456"
      name = "test-domain"
      arn  = "arn:aws:datazone:us-east-1:111111111111:domain/dzd-test123456"
    }
  }
}

mock_provider "time" {}

#####################################################################################
# Domain side
#####################################################################################

run "domain_share_inside_organization" {
  command = plan

  module {
    source = "./modules/cross-account-domain"
  }

  variables {
    domain_id           = "dzd-test123456"
    child_account_ids   = ["222222222222", "333333333333"]
    using_organizations = true
  }

  assert {
    condition     = aws_ram_resource_share.domain.allow_external_principals == false
    error_message = "Inside one Organization the share should not allow outside principals"
  }

  assert {
    condition     = toset(keys(aws_ram_principal_association.child)) == toset(["222222222222", "333333333333"])
    error_message = "One principal association per child account"
  }

  assert {
    condition     = aws_ram_resource_share.domain.name == "DataZone-test-domain-dzd-test123456"
    error_message = "Share name should include the domain name and ID"
  }

  assert {
    condition     = aws_ram_resource_association.domain.resource_arn == "arn:aws:datazone:us-east-1:111111111111:domain/dzd-test123456"
    error_message = "The domain should be added to the share"
  }

  assert {
    condition     = output.domain_account_id == "111111111111"
    error_message = "domain_account_id should be the account running the module"
  }
}

run "domain_share_outside_organization" {
  command = plan

  module {
    source = "./modules/cross-account-domain"
  }

  variables {
    domain_id         = "dzd-test123456"
    child_account_ids = ["222222222222"]
  }

  assert {
    condition     = aws_ram_resource_share.domain.allow_external_principals == true
    error_message = "Outside one Organization the share must allow principals from other accounts"
  }
}

run "domain_share_needs_children" {
  command = plan

  module {
    source = "./modules/cross-account-domain"
  }

  variables {
    domain_id         = "dzd-test123456"
    child_account_ids = []
  }

  expect_failures = [var.child_account_ids]
}

run "domain_share_bad_account_id" {
  command = plan

  module {
    source = "./modules/cross-account-domain"
  }

  variables {
    domain_id         = "dzd-test123456"
    child_account_ids = ["12345"]
  }

  expect_failures = [var.child_account_ids]
}

#####################################################################################
# Child side
#####################################################################################

run "child_outside_organization" {
  command = plan

  module {
    source = "./modules/cross-account-child"
  }

  variables {
    domain_id          = "dzd-test123456"
    domain_account_id  = "999999999999"
    resource_share_arn = "arn:aws:ram:us-east-1:999999999999:resource-share/abc-123"
  }

  assert {
    condition     = length(aws_ram_resource_share_accepter.this) == 1
    error_message = "Outside one Organization the child must accept the share"
  }

  assert {
    condition     = aws_ram_resource_share_accepter.this[0].share_arn == "arn:aws:ram:us-east-1:999999999999:resource-share/abc-123"
    error_message = "The child should accept the given share"
  }

  assert {
    condition     = time_sleep.share_propagation.create_duration == "60s"
    error_message = "The child should wait for the share to arrive"
  }

  assert {
    condition     = output.domain_id == "dzd-test123456"
    error_message = "domain_id output should pass the domain through"
  }
}

run "child_inside_organization" {
  command = plan

  module {
    source = "./modules/cross-account-child"
  }

  variables {
    domain_id           = "dzd-test123456"
    domain_account_id   = "999999999999"
    resource_share_arn  = "arn:aws:ram:us-east-1:999999999999:resource-share/abc-123"
    using_organizations = true
  }

  assert {
    condition     = length(aws_ram_resource_share_accepter.this) == 0
    error_message = "Inside one Organization the share is accepted automatically"
  }
}

run "child_region_mismatch" {
  command = plan

  module {
    source = "./modules/cross-account-child"
  }

  variables {
    domain_id          = "dzd-test123456"
    domain_account_id  = "999999999999"
    resource_share_arn = "arn:aws:ram:us-west-2:999999999999:resource-share/abc-123"
  }

  expect_failures = [terraform_data.region_check]
}

run "child_bad_share_arn" {
  command = plan

  module {
    source = "./modules/cross-account-child"
  }

  variables {
    domain_id          = "dzd-test123456"
    domain_account_id  = "999999999999"
    resource_share_arn = "not-an-arn"
  }

  expect_failures = [var.resource_share_arn]
}
