#####################################################################################
# VPC Module Tests
# Plan-only with mock providers: no AWS credentials needed, nothing is created.
#####################################################################################

mock_provider "aws" {
  mock_data "aws_region" {
    defaults = {
      id     = "us-east-1"
      region = "us-east-1"
    }
  }

  mock_data "aws_availability_zones" {
    defaults = {
      names = ["us-east-1a", "us-east-1b", "us-east-1c", "us-east-1d", "us-east-1e"]
    }
  }
}

run "vpc_defaults" {
  command = plan

  module {
    source = "./modules/multi-account-vpc-example"
  }

  assert {
    condition     = aws_vpc.this.cidr_block == "10.38.0.0/16"
    error_message = "Default CIDR should be 10.38.0.0/16"
  }

  assert {
    condition     = aws_vpc.this.enable_dns_support && aws_vpc.this.enable_dns_hostnames
    error_message = "DNS support and hostnames must be on"
  }

  assert {
    condition     = length(aws_subnet.private) == 4
    error_message = "Default is 4 private subnets"
  }

  assert {
    condition     = aws_vpc.this.tags["Name"] == "SageMakerUnifiedStudioVPC"
    error_message = "VPC name should follow the console wizard layout"
  }

  assert {
    condition     = aws_vpc.this.tags["CreatedForUseWithSageMakerUnifiedStudio"] == "true"
    error_message = "VPC should carry the SMUS tag"
  }
}

run "vpc_three_private_subnets" {
  command = plan

  module {
    source = "./modules/multi-account-vpc-example"
  }

  variables {
    private_subnet_count = 3
    name_prefix          = "Custom"
  }

  assert {
    condition     = length(aws_subnet.private) == 3
    error_message = "Should create 3 private subnets"
  }

  assert {
    condition     = aws_vpc.this.tags["Name"] == "CustomVPC"
    error_message = "name_prefix should be used in the VPC name"
  }
}

run "vpc_bad_cidr" {
  command = plan

  module {
    source = "./modules/multi-account-vpc-example"
  }

  variables {
    vpc_cidr = "not-a-cidr"
  }

  expect_failures = [var.vpc_cidr]
}

run "vpc_subnet_count_out_of_range" {
  command = plan

  module {
    source = "./modules/multi-account-vpc-example"
  }

  variables {
    private_subnet_count = 5
  }

  expect_failures = [var.private_subnet_count]
}
