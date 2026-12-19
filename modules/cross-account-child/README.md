<!-- BEGIN_TF_DOCS -->
# Cross-Account Module: Child Side

This module prepares one child AWS account to use a SageMaker Unified Studio domain that [`cross-account-domain`](../cross-account-domain) has shared with it.

Run it **once per child account**, with **that account's** AWS provider.

## What it creates

| Step | What happens |
|---|---|
| 1 | Checks this account uses the same region as the share, and stops the plan if not |
| 2 | Accepts the share. Skipped when `using_organizations = true` |
| 3 | Creates the Provisioning and ManageAccess IAM roles, using [`blueprint-bootstrap`](../blueprint-bootstrap). They trust the domain account |
| 4 | Waits 60 seconds for the share to reach this account |

After this, use [`blueprint`](../blueprint) with this account's provider to turn on blueprints here. Project profiles in the domain can then build environments in this account by setting `account_id` on a line.

## Usage

```hcl
module "child_b" {
  source    = "../../modules/cross-account-child"
  providers = { aws = aws.account_b }

  domain_id           = module.domain.domain_id
  domain_account_id   = module.share.domain_account_id
  resource_share_arn  = module.share.resource_share_arn
  using_organizations = true
}

module "datalake_in_b" {
  source    = "../../modules/blueprint"
  providers = { aws = aws.account_b, awscc = awscc.account_b }

  domain_id              = module.child_b.domain_id # waits for the share
  blueprint_name         = "DataLake"
  provisioning_role_arn  = module.child_b.provisioning_role_arn
  manage_access_role_arn = module.child_b.manage_access_role_arn
  # regional_parameters: this account's VPC, subnets and S3 location
}
```

## Notes

- Use this module's `domain_id` output in anything that runs as this account. It waits for the share. Right after a share is created, calls from the child account can fail with `Unauthorized` for a short time.
- `using_organizations` must match the value given to `cross-account-domain`.

## Known issue: Lake Formation admins left behind after a teardown

When DataZone builds a project's environments in this account, it adds this module's Provisioning and ManageAccess roles to the account's **Lake Formation data lake administrators**. Destroying the domain deletes the roles, but DataZone does not remove them from that list. Terraform does not manage the list either, because it is one setting for the whole account, shared by every domain.

Lake Formation checks the whole admin list whenever an entry is added. One deleted role in the list makes the next domain's Tooling environment fail with:

```
Failed to add ... as data lake administrator: invalid principal detected
```

After you destroy a domain, remove the admins whose roles no longer exist, in each child account. Keep the other entries and every other setting. For example, in the Lake Formation console under **Administrative roles and tasks**, or with `aws lakeformation get-data-lake-settings` and `put-data-lake-settings`.

## Requirements

| Name | Version |
|------|---------|
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.7 |
| <a name="requirement_aws"></a> [aws](#requirement\_aws) | >= 6.51.0 |
| <a name="requirement_time"></a> [time](#requirement\_time) | >= 0.13.1 |

## Providers

| Name | Version |
|------|---------|
| <a name="provider_aws"></a> [aws](#provider\_aws) | >= 6.51.0 |
| <a name="provider_terraform"></a> [terraform](#provider\_terraform) | n/a |
| <a name="provider_time"></a> [time](#provider\_time) | >= 0.13.1 |

## Modules

| Name | Source | Version |
|------|--------|---------|
| <a name="module_bootstrap"></a> [bootstrap](#module\_bootstrap) | ../blueprint-bootstrap | n/a |

## Resources

| Name | Type |
|------|------|
| [aws_ram_resource_share_accepter.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ram_resource_share_accepter) | resource |
| [terraform_data.region_check](https://registry.terraform.io/providers/hashicorp/terraform/latest/docs/resources/data) | resource |
| [time_sleep.share_propagation](https://registry.terraform.io/providers/hashicorp/time/latest/docs/resources/sleep) | resource |
| [aws_region.current](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/region) | data source |

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| <a name="input_domain_account_id"></a> [domain\_account\_id](#input\_domain\_account\_id) | AWS account ID that owns the domain. The IAM roles created here trust this account. Use the domain\_account\_id output of modules/cross-account-domain. | `string` | n/a | yes |
| <a name="input_domain_id"></a> [domain\_id](#input\_domain\_id) | The ID of the shared SageMaker Unified Studio domain. | `string` | n/a | yes |
| <a name="input_resource_share_arn"></a> [resource\_share\_arn](#input\_resource\_share\_arn) | ARN of the RAM share that shares the domain with this account. Use the resource\_share\_arn output of modules/cross-account-domain. | `string` | n/a | yes |
| <a name="input_tags"></a> [tags](#input\_tags) | Tags for the IAM roles. | `map(string)` | `{}` | no |
| <a name="input_using_organizations"></a> [using\_organizations](#input\_using\_organizations) | Set to true when this account and the domain account are in one AWS Organization with RAM sharing turned on. The share is then accepted automatically, and the accept step is skipped. Must match the value given to modules/cross-account-domain. | `bool` | `false` | no |

## Outputs

| Name | Description |
|------|-------------|
| <a name="output_domain_id"></a> [domain\_id](#output\_domain\_id) | ID of the shared domain. Waits for the share to reach this account. Use this, not the domain module's output, in anything that runs as this account (for example modules/blueprint). |
| <a name="output_manage_access_role_arn"></a> [manage\_access\_role\_arn](#output\_manage\_access\_role\_arn) | ARN of the ManageAccess role in this account. Waits for the share to reach this account. |
| <a name="output_provisioning_role_arn"></a> [provisioning\_role\_arn](#output\_provisioning\_role\_arn) | ARN of the Provisioning role in this account. Waits for the share to reach this account. |
<!-- END_TF_DOCS -->