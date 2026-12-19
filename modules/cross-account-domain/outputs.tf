output "domain_id" {
  description = "ID of the shared domain."
  value       = data.aws_datazone_domain.this.id
}

output "domain_account_id" {
  description = "AWS account ID that owns the domain. Pass it to modules/cross-account-child."
  value       = data.aws_caller_identity.current.account_id
}

output "resource_share_arn" {
  description = "ARN of the RAM share. Pass it to modules/cross-account-child. Waits until the domain and all child accounts are added to the share."
  value       = aws_ram_resource_share.domain.arn

  depends_on = [
    aws_ram_resource_association.domain,
    aws_ram_principal_association.child,
  ]
}

output "resource_share_name" {
  description = "Name of the RAM share."
  value       = aws_ram_resource_share.domain.name
}
