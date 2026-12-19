<!-- BEGIN_TF_DOCS -->
# Cross-Account Producer and Consumer Example

This example runs one SageMaker Unified Studio domain across three AWS accounts:

- **Account A (Governance)**: holds the domain, the project profiles and the projects
- **Account B (Producer)**: project environments for data engineering (Tooling and DataLake: Glue, Athena)
- **Account C (Consumer)**: project environments for analytics (Tooling and DataLake: Glue, Athena)

People work in projects in Account A. Their environments are built in Account B or C.

## How it fits together

| Step | Runs as | Module |
|---|---|---|
| 1. Create the domain | Account A | root module (`../..`) |
| 2. Share the domain with B and C | Account A, once | [`cross-account-domain`](../../modules/cross-account-domain) |
| 3. Accept the share, create the IAM roles, wait for the share | Each child, once | [`cross-account-child`](../../modules/cross-account-child) |
| 4. Create a VPC and an S3 bucket | Each child | local folder `modules/cross-account-vpc-example` |
| 5. Turn on the Tooling and DataLake blueprints | Each child | [`blueprint`](../../modules/blueprint) |
| 6. Create a project profile per child, with `account_id` on each line | Account A | [`project-profile`](../../modules/project-profile) |
| 7. Create a project from each profile, and add members | Account A | [`project`](../../modules/project), [`project-membership`](../../modules/project-membership) |

Use `enable_account_b` and `enable_account_c` to build it step by step, for example A and B first.

## Before you start

1. Three AWS accounts in the same region, each with an AWS CLI profile. Put the profile names and account IDs in `terraform.tfvars` (see `terraform.tfvars.example`).
2. **Account A** needs an existing VPC tagged `Name = SageMakerUnifiedStudioVPC`, with private subnets tagged `Name = SageMakerUnifiedStudioPrivateSubnet*`. The console quick setup creates these.
3. With `enable_sso = true` (the default), Account A needs IAM Identity Center turned on.
4. Set `using_organizations = true` only if all three accounts are in one AWS Organization with RAM sharing turned on.
5. Accounts B and C each need room for one more VPC. The default limit is 5 per region.

## What it creates

```
Account A (Governance)
├── Domain (V2), Tooling blueprint, domain IAM roles, S3 bucket
├── Model governance project
├── RAM share of the domain, shared with B and C
├── Producer project profile → environments in Account B
├── Consumer project profile → environments in Account C
├── Producer project
└── Consumer project

Account B (Producer)  and  Account C (Consumer), each:
├── VPC (modules/cross-account-vpc-example), with a NAT gateway
├── S3 bucket for project data
├── Provisioning and ManageAccess IAM roles, trusting Account A
└── Blueprints: Tooling, DataLake
```

## Try it: share data from producer to consumer

After `terraform apply`, [`data_share_demo.py`](data\_share\_demo.py) (Python 3.9 or later, recent `boto3`) moves data from the producer to the consumer:

| Step | Project | What happens |
|---|---|---|
| 1-2 | Producer (B) | Loads fake source rows into two raw Iceberg tables, then builds a modeled `customer` table (Athena) |
| 3 | Producer (B) | Runs the project's Glue data source and publishes the `customer` asset |
| 4-5 | Consumer (C) | Subscribes. The request is accepted (or approved automatically) and DataZone grants access across accounts |
| 6 | Consumer (C) | Queries `customer` from its own project and account |

It runs as **one identity**: an owner of both projects in the domain account (A). For the data steps it asks DataZone for short-lived credentials for each project's own role (`get_environment_credentials`), so no new IAM roles are needed. Every step is skipped when already done. The data is made up, and Athena and S3 costs are a few cents.

```bash
pip install --upgrade boto3

DOMAIN_ID=$(terraform output -raw domain_id)
PRODUCER=$(terraform output -raw producer_project_id)
CONSUMER=$(terraform output -raw consumer_project_id)

# Read-only check first, then drop --dry-run for the real run
python data_share_demo.py --profile <domain-account-profile> --region us-east-1 \
  --domain-id "$DOMAIN_ID" --producer-project "$PRODUCER" --consumer-project "$CONSUMER" --dry-run
```

**Before you destroy the example,** revoke the consumer's subscription (`aws datazone revoke-subscription`). While a subscription grant exists, DataZone can fail to delete the consumer's DataLake environment with `Unable to modify ... while there are Subscription Grants`.

## Things to know

- **The VPC folder is part of the example only.** `modules/cross-account-vpc-example` builds a VPC like the console's, so the example can start from empty child accounts. In a real deployment, pass in the VPCs you already have.
- **Cost:** each child VPC has a NAT gateway, which costs money while it exists.
- **Project creation:** the example lets all domain users create projects from both profiles (`all_users = true`).
- **The default security group** of each new VPC has all its rules removed.
- [`data-mesh-workflows.md`](data-mesh-workflows.md) explains in plain words how data moves between the producer and consumer accounts.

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
| <a name="provider_aws.account_a"></a> [aws.account\_a](#provider\_aws.account\_a) | >= 6.37.0 |
| <a name="provider_aws.account_b"></a> [aws.account\_b](#provider\_aws.account\_b) | >= 6.37.0 |
| <a name="provider_aws.account_c"></a> [aws.account\_c](#provider\_aws.account\_c) | >= 6.37.0 |
| <a name="provider_random"></a> [random](#provider\_random) | >= 3.8.1 |

## Modules

| Name | Source | Version |
|------|--------|---------|
| <a name="module_blueprints_account_b"></a> [blueprints\_account\_b](#module\_blueprints\_account\_b) | ../../modules/blueprint | n/a |
| <a name="module_blueprints_account_c"></a> [blueprints\_account\_c](#module\_blueprints\_account\_c) | ../../modules/blueprint | n/a |
| <a name="module_consumer_membership"></a> [consumer\_membership](#module\_consumer\_membership) | ../../modules/project-membership | n/a |
| <a name="module_consumer_profile"></a> [consumer\_profile](#module\_consumer\_profile) | ../../modules/project-profile | n/a |
| <a name="module_consumer_project"></a> [consumer\_project](#module\_consumer\_project) | ../../modules/project | n/a |
| <a name="module_cross_account_child_b"></a> [cross\_account\_child\_b](#module\_cross\_account\_child\_b) | ../../modules/cross-account-child | n/a |
| <a name="module_cross_account_child_c"></a> [cross\_account\_child\_c](#module\_cross\_account\_child\_c) | ../../modules/cross-account-child | n/a |
| <a name="module_cross_account_domain"></a> [cross\_account\_domain](#module\_cross\_account\_domain) | ../../modules/cross-account-domain | n/a |
| <a name="module_domain"></a> [domain](#module\_domain) | ../.. | n/a |
| <a name="module_producer_membership"></a> [producer\_membership](#module\_producer\_membership) | ../../modules/project-membership | n/a |
| <a name="module_producer_profile"></a> [producer\_profile](#module\_producer\_profile) | ../../modules/project-profile | n/a |
| <a name="module_producer_project"></a> [producer\_project](#module\_producer\_project) | ../../modules/project | n/a |
| <a name="module_project_grants"></a> [project\_grants](#module\_project\_grants) | ../../modules/policy-grant-create-project | n/a |
| <a name="module_tooling_blueprint_account_b"></a> [tooling\_blueprint\_account\_b](#module\_tooling\_blueprint\_account\_b) | ../../modules/blueprint | n/a |
| <a name="module_tooling_blueprint_account_c"></a> [tooling\_blueprint\_account\_c](#module\_tooling\_blueprint\_account\_c) | ../../modules/blueprint | n/a |
| <a name="module_vpc_account_b"></a> [vpc\_account\_b](#module\_vpc\_account\_b) | ./modules/cross-account-vpc-example | n/a |
| <a name="module_vpc_account_c"></a> [vpc\_account\_c](#module\_vpc\_account\_c) | ./modules/cross-account-vpc-example | n/a |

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
| [aws_subnets.account_a_private](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/subnets) | data source |
| [aws_vpc.account_a](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/vpc) | data source |

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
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