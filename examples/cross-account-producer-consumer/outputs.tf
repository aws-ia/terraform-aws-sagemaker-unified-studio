# --- Domain Outputs (always available) ---

output "domain_id" {
  description = "ID of the SMUS domain in Account A"
  value       = module.domain.domain_id
}

output "domain_url" {
  description = "Portal URL of the SMUS domain"
  value       = module.domain.domain_url
}

output "domain_root_unit_id" {
  description = "Root domain unit ID"
  value       = module.domain.domain_root_unit_id
}

# --- VPC Outputs ---

output "account_a_vpc_id" {
  description = "VPC ID used in Account A (existing SageMaker VPC)"
  value       = data.aws_vpc.account_a.id
}

output "account_b_vpc_id" {
  description = "VPC ID created in Account B"
  value       = var.enable_account_b ? module.vpc_account_b[0].vpc_id : null
}

output "account_c_vpc_id" {
  description = "VPC ID created in Account C"
  value       = var.enable_account_c ? module.vpc_account_c[0].vpc_id : null
}

# --- Account B (Producer) Outputs ---

output "account_b_provisioning_role_arn" {
  description = "Provisioning role ARN in Account B"
  value       = var.enable_account_b ? module.cross_account_child_b[0].provisioning_role_arn : null
}

output "account_b_manage_access_role_arn" {
  description = "ManageAccess role ARN in Account B"
  value       = var.enable_account_b ? module.cross_account_child_b[0].manage_access_role_arn : null
}

output "account_b_blueprint_ids" {
  description = "Blueprint entity IDs configured in Account B"
  value       = { for k, bp in module.blueprints_account_b : k => bp.entity_id }
}

output "producer_profile_id" {
  description = "ID of the producer project profile"
  value       = var.enable_account_b ? module.producer_profile[0].project_profile_id : null
}

output "producer_project_id" {
  description = "ID of the producer project"
  value       = var.enable_account_b ? module.producer_project[0].project_id : null
}

# --- Account C (Consumer) Outputs ---

output "account_c_provisioning_role_arn" {
  description = "Provisioning role ARN in Account C"
  value       = var.enable_account_c ? module.cross_account_child_c[0].provisioning_role_arn : null
}

output "account_c_manage_access_role_arn" {
  description = "ManageAccess role ARN in Account C"
  value       = var.enable_account_c ? module.cross_account_child_c[0].manage_access_role_arn : null
}

output "account_c_blueprint_ids" {
  description = "Blueprint entity IDs configured in Account C"
  value       = { for k, bp in module.blueprints_account_c : k => bp.entity_id }
}

output "consumer_profile_id" {
  description = "ID of the consumer project profile"
  value       = var.enable_account_c ? module.consumer_profile[0].project_profile_id : null
}

output "consumer_project_id" {
  description = "ID of the consumer project"
  value       = var.enable_account_c ? module.consumer_project[0].project_id : null
}
