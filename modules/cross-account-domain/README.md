<!-- BEGIN_TF_DOCS -->
# Cross-Account Module: Domain Side

This module shares a SageMaker Unified Studio domain with one or more other AWS accounts (child accounts). Projects in the domain can then build their environments in those accounts.

Run it **once**, with the **domain account's** AWS provider. Then run [`cross-account-child`](../cross-account-child) once in each child account.

## What it creates

| Step | Resource |
|---|---|
| 1 | A RAM share for the domain (RAM is the AWS service for sharing resources between accounts) |
| 2 | The domain, added to the share |
| 3 | Each child account, added to the share |

`using_organizations` decides how the share is set up:

| `using_organizations` | Share allows accounts outside your AWS Organization | Child must accept the share |
|---|---|---|
| `true` | No | No, accepted automatically |
| `false` (default) | Yes | Yes, `cross-account-child` does it |

Use `true` only when all accounts are in one AWS Organization with RAM sharing turned on.

## Usage

```hcl
module "share" {
  source    = "../../modules/cross-account-domain"
  providers = { aws = aws.domain }

  domain_id           = module.domain.domain_id
  child_account_ids   = ["222222222222", "333333333333"]
  using_organizations = true
}
```

Pass `resource_share_arn` and `domain_account_id` to each `cross-account-child` call.

## Notes

- The `resource_share_arn` output waits until the domain and every child account are in the share.
- To add or remove a child account, change `child_account_ids`. The other children are not touched.

## Requirements

| Name | Version |
|------|---------|
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.7 |
| <a name="requirement_aws"></a> [aws](#requirement\_aws) | >= 6.51.0 |

## Providers

| Name | Version |
|------|---------|
| <a name="provider_aws"></a> [aws](#provider\_aws) | >= 6.51.0 |

## Modules

No modules.

## Resources

| Name | Type |
|------|------|
| [aws_ram_principal_association.child](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ram_principal_association) | resource |
| [aws_ram_resource_association.domain](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ram_resource_association) | resource |
| [aws_ram_resource_share.domain](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ram_resource_share) | resource |
| [aws_caller_identity.current](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/caller_identity) | data source |
| [aws_datazone_domain.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/datazone_domain) | data source |

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| <a name="input_child_account_ids"></a> [child\_account\_ids](#input\_child\_account\_ids) | AWS account IDs to share the domain with. Each one then runs modules/cross-account-child. | `list(string)` | n/a | yes |
| <a name="input_domain_id"></a> [domain\_id](#input\_domain\_id) | The ID of the SageMaker Unified Studio domain to share. | `string` | n/a | yes |
| <a name="input_tags"></a> [tags](#input\_tags) | Tags for the RAM share. | `map(string)` | `{}` | no |
| <a name="input_using_organizations"></a> [using\_organizations](#input\_using\_organizations) | Set to true when the domain account and all child accounts are in one AWS Organization with RAM sharing turned on. The share then stays inside the Organization and is accepted automatically. When false, the share allows principals outside the Organization and each child must accept it. | `bool` | `false` | no |

## Outputs

| Name | Description |
|------|-------------|
| <a name="output_domain_account_id"></a> [domain\_account\_id](#output\_domain\_account\_id) | AWS account ID that owns the domain. Pass it to modules/cross-account-child. |
| <a name="output_domain_id"></a> [domain\_id](#output\_domain\_id) | ID of the shared domain. |
| <a name="output_resource_share_arn"></a> [resource\_share\_arn](#output\_resource\_share\_arn) | ARN of the RAM share. Pass it to modules/cross-account-child. Waits until the domain and all child accounts are added to the share. |
| <a name="output_resource_share_name"></a> [resource\_share\_name](#output\_resource\_share\_name) | Name of the RAM share. |
<!-- END_TF_DOCS -->