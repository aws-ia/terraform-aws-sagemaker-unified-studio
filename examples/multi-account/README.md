<!-- BEGIN_TF_DOCS -->
# Multi-Account SageMaker Unified Studio Deployment

This example demonstrates deploying SageMaker Unified Studio across three AWS accounts:

- **Account A (Domain)** — Hosts the SMUS domain, Tooling blueprint, project profiles, and projects
- **Account B (Producer)** — Delegated account with Athena/Glue, EMR, Airflow, and Redshift capabilities
- **Account C (Consumer)** — Delegated account with Athena/Glue, Airflow, and SageMaker ML capabilities

## Prerequisites

1. Three AWS accounts with cross-account IAM roles (`TerraformDeployRole`) that allow the deployment principal to assume roles
2. VPCs and subnets configured in each account
3. S3 buckets in Accounts B and C for blueprint storage
4. AWS IAM Identity Center configured (if using SSO)

## Architecture

```
Account A (Domain)
├── SMUS Domain (V2)
├── Tooling Blueprint
├── Domain IAM Roles (Execution, Service, QueryExecution)
├── S3 Bucket (domain storage)
├── Model Governance Project
├── Producer Project Profile → references Account B blueprints
├── Consumer Project Profile → references Account C blueprints
├── Producer Project
└── Consumer Project

Account B (Producer)
├── Bootstrap IAM Roles (Provisioning, ManageAccess) — trust Account A
└── Blueprints: DataLake, LakehouseCatalog, RedshiftServerless,
    EmrServerless, EmrOnEc2, Workflows

Account C (Consumer)
├── Bootstrap IAM Roles (Provisioning, ManageAccess) — trust Account A
└── Blueprints: DataLake, LakehouseCatalog, Workflows, MLExperiments
```

## Requirements

| Name | Version |
|------|---------|
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.7 |
| <a name="requirement_aws"></a> [aws](#requirement\_aws) | >= 6.37.0 |
| <a name="requirement_awscc"></a> [awscc](#requirement\_awscc) | >= 1.76.0 |
| <a name="requirement_random"></a> [random](#requirement\_random) | >= 3.8.1 |
| <a name="requirement_time"></a> [time](#requirement\_time) | >= 0.13.1 |

## Providers

| Name | Version |
|------|---------|
| <a name="provider_aws.account_a"></a> [aws.account\_a](#provider\_aws.account\_a) | 6.73.0 |
| <a name="provider_aws.account_b"></a> [aws.account\_b](#provider\_aws.account\_b) | 6.73.0 |
| <a name="provider_aws.account_c"></a> [aws.account\_c](#provider\_aws.account\_c) | 6.73.0 |
| <a name="provider_random"></a> [random](#provider\_random) | 3.9.1 |

## Modules

| Name | Source | Version |
|------|--------|---------|
| <a name="module_blueprints_account_b"></a> [blueprints\_account\_b](#module\_blueprints\_account\_b) | ../../modules/blueprint | n/a |
| <a name="module_blueprints_account_c"></a> [blueprints\_account\_c](#module\_blueprints\_account\_c) | ../../modules/blueprint | n/a |
| <a name="module_consumer_membership"></a> [consumer\_membership](#module\_consumer\_membership) | ../../modules/project-membership | n/a |
| <a name="module_consumer_profile"></a> [consumer\_profile](#module\_consumer\_profile) | ../../modules/project-profile | n/a |
| <a name="module_consumer_project"></a> [consumer\_project](#module\_consumer\_project) | ../../modules/project | n/a |
| <a name="module_cross_account_b"></a> [cross\_account\_b](#module\_cross\_account\_b) | ../../modules/cross-account | n/a |
| <a name="module_cross_account_c"></a> [cross\_account\_c](#module\_cross\_account\_c) | ../../modules/cross-account | n/a |
| <a name="module_domain"></a> [domain](#module\_domain) | ../.. | n/a |
| <a name="module_producer_membership"></a> [producer\_membership](#module\_producer\_membership) | ../../modules/project-membership | n/a |
| <a name="module_producer_profile"></a> [producer\_profile](#module\_producer\_profile) | ../../modules/project-profile | n/a |
| <a name="module_producer_project"></a> [producer\_project](#module\_producer\_project) | ../../modules/project | n/a |
| <a name="module_project_grants"></a> [project\_grants](#module\_project\_grants) | ../../modules/policy-grant-create-project | n/a |
| <a name="module_tooling_blueprint_account_b"></a> [tooling\_blueprint\_account\_b](#module\_tooling\_blueprint\_account\_b) | ../../modules/blueprint | n/a |
| <a name="module_tooling_blueprint_account_c"></a> [tooling\_blueprint\_account\_c](#module\_tooling\_blueprint\_account\_c) | ../../modules/blueprint | n/a |
| <a name="module_vpc_account_b"></a> [vpc\_account\_b](#module\_vpc\_account\_b) | ../../modules/vpc | n/a |
| <a name="module_vpc_account_c"></a> [vpc\_account\_c](#module\_vpc\_account\_c) | ../../modules/vpc | n/a |

## Resources

| Name | Type |
|------|------|
| [aws_datazone_user_profile.consumer_users](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/datazone_user_profile) | resource |
| [aws_datazone_user_profile.producer_users](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/datazone_user_profile) | resource |
| [aws_s3_bucket.account_b](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket) | resource |
| [aws_s3_bucket.account_c](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket) | resource |
| [aws_s3_bucket_public_access_block.account_b](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_public_access_block) | resource |
| [aws_s3_bucket_public_access_block.account_c](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_public_access_block) | resource |
| [aws_s3_bucket_server_side_encryption_configuration.account_b](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_server_side_encryption_configuration) | resource |
| [aws_s3_bucket_server_side_encryption_configuration.account_c](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_server_side_encryption_configuration) | resource |
| [aws_s3_bucket_versioning.account_b](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_versioning) | resource |
| [aws_s3_bucket_versioning.account_c](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_versioning) | resource |
| [random_id.project_suffix](https://registry.terraform.io/providers/hashicorp/random/latest/docs/resources/id) | resource |
| [aws_datazone_environment_blueprint.account_b](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/datazone_environment_blueprint) | data source |
| [aws_datazone_environment_blueprint.account_b_tooling](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/datazone_environment_blueprint) | data source |
| [aws_datazone_environment_blueprint.account_c](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/datazone_environment_blueprint) | data source |
| [aws_datazone_environment_blueprint.account_c_tooling](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/datazone_environment_blueprint) | data source |
| [aws_subnets.account_a_private](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/subnets) | data source |
| [aws_vpc.account_a](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/vpc) | data source |

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| <a name="input_account_a_id"></a> [account\_a\_id](#input\_account\_a\_id) | AWS Account ID for the domain account (Account A) | `string` | n/a | yes |
| <a name="input_aws_profile_account_a"></a> [aws\_profile\_account\_a](#input\_aws\_profile\_account\_a) | AWS CLI profile name for Account A (domain account) | `string` | n/a | yes |
| <a name="input_account_b_id"></a> [account\_b\_id](#input\_account\_b\_id) | AWS Account ID for the producer account (Account B). Required when enable\_account\_b = true. | `string` | `""` | no |
| <a name="input_account_c_id"></a> [account\_c\_id](#input\_account\_c\_id) | AWS Account ID for the consumer account (Account C). Required when enable\_account\_c = true. | `string` | `""` | no |
| <a name="input_aws_profile_account_b"></a> [aws\_profile\_account\_b](#input\_aws\_profile\_account\_b) | AWS CLI profile name for Account B (producer account). Can be any valid profile when enable\_account\_b = false. | `string` | `""` | no |
| <a name="input_aws_profile_account_c"></a> [aws\_profile\_account\_c](#input\_aws\_profile\_account\_c) | AWS CLI profile name for Account C (consumer account). Can be any valid profile when enable\_account\_c = false. | `string` | `""` | no |
| <a name="input_aws_region"></a> [aws\_region](#input\_aws\_region) | AWS region for all accounts | `string` | `"us-east-1"` | no |
| <a name="input_consumer_users"></a> [consumer\_users](#input\_consumer\_users) | SSO user identifiers to add as members of the consumer project | `list(string)` | `[]` | no |
| <a name="input_domain_name"></a> [domain\_name](#input\_domain\_name) | Name of the SageMaker Unified Studio domain | `string` | `"multi-account-domain"` | no |
| <a name="input_enable_account_b"></a> [enable\_account\_b](#input\_enable\_account\_b) | Enable Account B (producer) deployment — VPC, bootstrap, blueprints, profile, and project | `bool` | `true` | no |
| <a name="input_enable_account_c"></a> [enable\_account\_c](#input\_enable\_account\_c) | Enable Account C (consumer) deployment — VPC, bootstrap, blueprints, profile, and project | `bool` | `true` | no |
| <a name="input_enable_sso"></a> [enable\_sso](#input\_enable\_sso) | Enable SSO on the domain using the default IAM Identity Center instance | `bool` | `true` | no |
| <a name="input_producer_users"></a> [producer\_users](#input\_producer\_users) | SSO user identifiers to add as members of the producer project | `list(string)` | `[]` | no |
| <a name="input_tags"></a> [tags](#input\_tags) | Tags to apply to all resources | `map(string)` | `{}` | no |
| <a name="input_using_organizations"></a> [using\_organizations](#input\_using\_organizations) | Set to true when Account A and the associated accounts are in the same AWS Organization with RAM sharing enabled. RAM shares are then auto-accepted and the accept step is skipped. | `bool` | `false` | no |

## Outputs

| Name | Description |
|------|-------------|
| <a name="output_account_a_vpc_id"></a> [account\_a\_vpc\_id](#output\_account\_a\_vpc\_id) | VPC ID used in Account A (existing SageMaker VPC) |
| <a name="output_account_b_blueprint_ids"></a> [account\_b\_blueprint\_ids](#output\_account\_b\_blueprint\_ids) | Blueprint entity IDs configured in Account B |
| <a name="output_account_b_manage_access_role_arn"></a> [account\_b\_manage\_access\_role\_arn](#output\_account\_b\_manage\_access\_role\_arn) | ManageAccess role ARN in Account B |
| <a name="output_account_b_provisioning_role_arn"></a> [account\_b\_provisioning\_role\_arn](#output\_account\_b\_provisioning\_role\_arn) | Provisioning role ARN in Account B |
| <a name="output_account_b_vpc_id"></a> [account\_b\_vpc\_id](#output\_account\_b\_vpc\_id) | VPC ID created in Account B |
| <a name="output_account_c_blueprint_ids"></a> [account\_c\_blueprint\_ids](#output\_account\_c\_blueprint\_ids) | Blueprint entity IDs configured in Account C |
| <a name="output_account_c_manage_access_role_arn"></a> [account\_c\_manage\_access\_role\_arn](#output\_account\_c\_manage\_access\_role\_arn) | ManageAccess role ARN in Account C |
| <a name="output_account_c_provisioning_role_arn"></a> [account\_c\_provisioning\_role\_arn](#output\_account\_c\_provisioning\_role\_arn) | Provisioning role ARN in Account C |
| <a name="output_account_c_vpc_id"></a> [account\_c\_vpc\_id](#output\_account\_c\_vpc\_id) | VPC ID created in Account C |
| <a name="output_consumer_profile_id"></a> [consumer\_profile\_id](#output\_consumer\_profile\_id) | ID of the consumer project profile |
| <a name="output_consumer_project_id"></a> [consumer\_project\_id](#output\_consumer\_project\_id) | ID of the consumer project |
| <a name="output_domain_id"></a> [domain\_id](#output\_domain\_id) | ID of the SMUS domain in Account A |
| <a name="output_domain_root_unit_id"></a> [domain\_root\_unit\_id](#output\_domain\_root\_unit\_id) | Root domain unit ID |
| <a name="output_domain_url"></a> [domain\_url](#output\_domain\_url) | Portal URL of the SMUS domain |
| <a name="output_producer_profile_id"></a> [producer\_profile\_id](#output\_producer\_profile\_id) | ID of the producer project profile |
| <a name="output_producer_project_id"></a> [producer\_project\_id](#output\_producer\_project\_id) | ID of the producer project |
<!-- END_TF_DOCS -->