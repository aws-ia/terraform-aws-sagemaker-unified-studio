variable "domain_id" {
  description = "The ID of the shared SageMaker Unified Studio domain."
  type        = string

  validation {
    condition     = can(regex("^dzd[-_][a-zA-Z0-9_-]{1,36}$", var.domain_id))
    error_message = "Domain ID must be in the format 'dzd_' or 'dzd-' followed by 1-36 alphanumeric characters, underscores, and hyphens."
  }
}

variable "domain_account_id" {
  description = "AWS account ID that owns the domain. The IAM roles created here trust this account. Use the domain_account_id output of modules/cross-account-domain."
  type        = string

  validation {
    condition     = can(regex("^[0-9]{12}$", var.domain_account_id))
    error_message = "Account ID must be a 12-digit number."
  }
}

variable "resource_share_arn" {
  description = "ARN of the RAM share that shares the domain with this account. Use the resource_share_arn output of modules/cross-account-domain."
  type        = string

  validation {
    condition     = can(regex("^arn:aws[a-zA-Z-]*:ram:[a-z0-9-]+:[0-9]{12}:resource-share/.+$", var.resource_share_arn))
    error_message = "Must be a RAM resource share ARN."
  }
}

variable "using_organizations" {
  description = "Set to true when this account and the domain account are in one AWS Organization with RAM sharing turned on. The share is then accepted automatically, and the accept step is skipped. Must match the value given to modules/cross-account-domain."
  type        = bool
  default     = false
}

variable "tags" {
  description = "Tags for the IAM roles."
  type        = map(string)
  default     = {}
}
