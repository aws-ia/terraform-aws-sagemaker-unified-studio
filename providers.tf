# Terraform and Provider Version Constraints
# Ensures compatibility with SageMaker Unified Studio resources

terraform {
  required_version = ">= 1.7"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.51.0"
    }
    awscc = {
      source  = "hashicorp/awscc"
      version = ">= 1.89.0"
    }
    time = {
      source  = "hashicorp/time"
      version = ">= 0.13.1"
    }
    random = {
      source  = "hashicorp/random"
      version = ">= 3.8.1"
    }
  }

  provider_meta "aws" {
    user_agent = ["AWS/1.0 aws-ia/sagemaker-unified-studio:0.3.0"]
  }
}
