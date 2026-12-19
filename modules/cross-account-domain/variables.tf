variable "domain_id" {
  description = "The ID of the SageMaker Unified Studio domain to share."
  type        = string

  validation {
    condition     = can(regex("^dzd[-_][a-zA-Z0-9_-]{1,36}$", var.domain_id))
    error_message = "Domain ID must be in the format 'dzd_' or 'dzd-' followed by 1-36 alphanumeric characters, underscores, and hyphens."
  }
}

variable "child_account_ids" {
  description = "AWS account IDs to share the domain with. Each one then runs modules/cross-account-child."
  type        = list(string)

  validation {
    condition     = length(var.child_account_ids) > 0 && alltrue([for id in var.child_account_ids : can(regex("^[0-9]{12}$", id))])
    error_message = "Give at least one child account ID, each a 12-digit number."
  }
}

variable "using_organizations" {
  description = "Set to true when the domain account and all child accounts are in one AWS Organization with RAM sharing turned on. The share then stays inside the Organization and is accepted automatically. When false, the share allows principals outside the Organization and each child must accept it."
  type        = bool
  default     = false
}

variable "tags" {
  description = "Tags for the RAM share."
  type        = map(string)
  default     = {}
}
