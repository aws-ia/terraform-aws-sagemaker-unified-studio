# Test fixture: creates subnets in the same run and passes them to the blueprint module,
# so the subnet IDs are unknown at plan time.
terraform {
  required_providers {
    aws   = { source = "hashicorp/aws" }
    awscc = { source = "hashicorp/awscc" }
    time  = { source = "hashicorp/time" }
  }
}

resource "aws_subnet" "private" {
  count      = 2
  vpc_id     = "vpc-abc123"
  cidr_block = cidrsubnet("10.0.0.0/16", 8, count.index)
}

module "blueprint" {
  source = "../../../modules/blueprint"

  domain_id      = "dzd-test123456"
  blueprint_name = "DataLake"

  regional_parameters = {
    us-east-1 = {
      vpc_id     = "vpc-abc123"
      subnet_ids = aws_subnet.private[*].id
      s3_uri     = "s3://test-bucket-123"
    }
  }
}
