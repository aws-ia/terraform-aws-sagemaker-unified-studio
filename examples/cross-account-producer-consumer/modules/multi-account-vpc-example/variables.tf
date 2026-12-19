variable "vpc_cidr" {
  description = "CIDR block for the VPC"
  type        = string
  default     = "10.38.0.0/16"

  validation {
    condition     = can(cidrhost(var.vpc_cidr, 0))
    error_message = "Must be a valid CIDR block."
  }
}

variable "name_prefix" {
  description = "Prefix for resource names"
  type        = string
  default     = "SageMakerUnifiedStudio"
}

variable "availability_zones" {
  description = "List of availability zones for private subnets. If empty, auto-selects up to 4 AZs in the region."
  type        = list(string)
  default     = []
}

variable "private_subnet_count" {
  description = "Number of private subnets to create (2-4). Must not exceed available AZs."
  type        = number
  default     = 4

  validation {
    condition     = var.private_subnet_count >= 2 && var.private_subnet_count <= 4
    error_message = "Must be between 2 and 4."
  }
}

variable "tags" {
  description = "Tags to apply to all resources"
  type        = map(string)
  default     = {}
}
