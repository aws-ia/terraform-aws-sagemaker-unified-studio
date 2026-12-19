output "domain_id" {
  description = "ID of the shared domain. Waits for the share to reach this account. Use this, not the domain module's output, in anything that runs as this account (for example modules/blueprint)."
  value       = var.domain_id

  depends_on = [time_sleep.share_propagation]
}

output "provisioning_role_arn" {
  description = "ARN of the Provisioning role in this account. Waits for the share to reach this account."
  value       = module.bootstrap.provisioning_role_arn

  depends_on = [time_sleep.share_propagation]
}

output "manage_access_role_arn" {
  description = "ARN of the ManageAccess role in this account. Waits for the share to reach this account."
  value       = module.bootstrap.manage_access_role_arn

  depends_on = [time_sleep.share_propagation]
}
