#####################################################################################
# Multi-Account SMUS Deployment Variables
#
# Account A: Domain account — hosts the SMUS domain, Tooling blueprint, projects
# Account B: Producer account — Athena/Glue/EMR/Airflow/Redshift capabilities
# Account C: Consumer account — Athena/Glue/Airflow/SageMaker ML capabilities
#
# VPCs are auto-created in each account using the modules/vpc module,
# replicating the same VPC the SMUS console wizard creates.
#####################################################################################

variable "aws_region" {
  description = "AWS region for all accounts"
  type        = string
  default     = "us-east-1"
}

# --- AWS CLI Profiles ---

variable "aws_profile_account_a" {
  description = "AWS CLI profile name for Account A (domain account)"
  type        = string
}

variable "aws_profile_account_b" {
  description = "AWS CLI profile name for Account B (producer account). Can be any valid profile when enable_account_b = false."
  type        = string
  default     = ""
}

variable "aws_profile_account_c" {
  description = "AWS CLI profile name for Account C (consumer account). Can be any valid profile when enable_account_c = false."
  type        = string
  default     = ""
}

# --- Account IDs (needed for IAM trust policies and blueprint delegation) ---

variable "account_a_id" {
  description = "AWS Account ID for the domain account (Account A)"
  type        = string

  validation {
    condition     = can(regex("^[0-9]{12}$", var.account_a_id))
    error_message = "Must be a 12-digit AWS account ID."
  }
}

variable "account_b_id" {
  description = "AWS Account ID for the producer account (Account B). Required when enable_account_b = true."
  type        = string
  default     = ""

  validation {
    condition     = var.account_b_id == "" || can(regex("^[0-9]{12}$", var.account_b_id))
    error_message = "Must be a 12-digit AWS account ID."
  }
}

variable "account_c_id" {
  description = "AWS Account ID for the consumer account (Account C). Required when enable_account_c = true."
  type        = string
  default     = ""

  validation {
    condition     = var.account_c_id == "" || can(regex("^[0-9]{12}$", var.account_c_id))
    error_message = "Must be a 12-digit AWS account ID."
  }
}

# --- Domain Configuration ---

variable "domain_name" {
  description = "Name of the SageMaker Unified Studio domain"
  type        = string
  default     = "multi-account-domain"
}

# --- SSO Configuration ---

variable "enable_sso" {
  description = "Enable SSO on the domain using the default IAM Identity Center instance"
  type        = bool
  default     = true
}

variable "producer_users" {
  description = "SSO user identifiers to add as members of the producer project"
  type        = list(string)
  default     = []
}

variable "consumer_users" {
  description = "SSO user identifiers to add as members of the consumer project"
  type        = list(string)
  default     = []
}

# --- Deployment Phases ---

variable "enable_account_b" {
  description = "Enable Account B (producer) deployment — VPC, bootstrap, blueprints, profile, and project"
  type        = bool
  default     = true
}

variable "enable_account_c" {
  description = "Enable Account C (consumer) deployment — VPC, bootstrap, blueprints, profile, and project"
  type        = bool
  default     = true
}

# --- Tags ---

variable "tags" {
  description = "Tags to apply to all resources"
  type        = map(string)
  default     = {}
}

variable "using_organizations" {
  description = "Set to true when Account A and the associated accounts are in the same AWS Organization with RAM sharing enabled. RAM shares are then auto-accepted and the accept step is skipped."
  type        = bool
  default     = false
}
