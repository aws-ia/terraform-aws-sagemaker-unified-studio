#####################################################################################
# Singular Project Profile Module
# Creates exactly one project profile per invocation.
# Tooling is always first (deployment_order = 0). Other ON_CREATE blueprints get
# deployment_order = 1; ON_DEMAND blueprints have no deployment order.
# Blueprint IDs are resolved internally by name via data source lookup.
#####################################################################################

data "aws_caller_identity" "current" {}
data "aws_region" "current" {}

# Data source needed to get root domain unit
data "aws_datazone_domain" "main" {
  id = var.domain_id
}

# Resolve blueprint IDs from names.
# Each entry's `blueprint` attribute is the managed blueprint name; the map key is
# only the environment configuration name. The blueprint ID is resolved here by name.
data "aws_datazone_environment_blueprint" "this" {
  for_each  = local.blueprint_names_to_lookup
  domain_id = var.domain_id
  name      = each.key
  managed   = true
}

# Marker resource that forces the blueprint configuration data source below to
# wait until all upstream blueprint modules have finished applying. The output
# value itself is unused — we only care about the dependency chain.
resource "terraform_data" "blueprint_dependencies" {
  input = var.blueprint_dependencies
}

# Verify ALL referenced blueprints are configured (enabled) for this domain.
# Blueprint IDs always resolve (managed blueprints exist in every domain), but that
# does NOT mean they are configured with VPC, roles, and enabled regions.
# Without this check, a project profile could reference an unconfigured blueprint,
# causing environment creation failures at project time.
#
# Only entries WITHOUT an account_id are checked. They are built in this account, so
# this account's provider can read their configuration. An entry with an account_id is
# built in another account, where this provider cannot read it, so it is not checked.
# The caller must make sure the blueprint module ran in that account. Which entries are
# checked depends only on var.blueprints, so it is known at plan time.
#
# The id below includes var.blueprint_dependencies (as an empty string), so this read
# waits until the blueprint modules have been applied.
data "awscc_datazone_environment_blueprint_configuration" "this" {
  for_each = local.validated_blueprint_ids
  id       = "${var.domain_id}|${each.value}${join("", var.blueprint_dependencies) == "" ? "" : ""}"
}

locals {
  account_id = data.aws_caller_identity.current.account_id
  region     = data.aws_region.current.region

  # Account for the Tooling environment. Tooling is always created, so var.blueprints
  # needs no "Tooling" entry. Add one with an account_id only to build Tooling in
  # another account. That entry sets the account and nothing else.
  tooling_account_id = coalesce(try(var.blueprints["Tooling"].account_id, null), local.account_id)

  # Entry name -> managed blueprint name to look up. The entry name (the map key) only
  # labels the environment configuration. The blueprint comes from `blueprint`.
  lookup_names = {
    for name, bp in var.blueprints : name => bp.blueprint
  }

  # Tooling always uses the "Tooling" blueprint, even when var.blueprints has a
  # "Tooling" entry.
  tooling_lookup_name = "Tooling"

  # Unique set of blueprint names to look up (always includes Tooling).
  blueprint_names_to_lookup = toset(concat([local.tooling_lookup_name], values(local.lookup_names)))

  # Blueprint ID per entry name. Tooling is set first and any "Tooling" entry is skipped
  # in the second block, so its `blueprint` field is ignored.
  blueprint_ids = merge(
    {
      "Tooling" = data.aws_datazone_environment_blueprint.this[local.tooling_lookup_name].id
    },
    {
      for name, lk in local.lookup_names : name => data.aws_datazone_environment_blueprint.this[lk].id
      if name != "Tooling"
    }
  )

  # Lines checked from here: those with no account_id (built in this account).
  validated_blueprint_ids = {
    for name, id in local.blueprint_ids : name => id
    if try(var.blueprints[name].account_id, null) == null
  }

  # Non-tooling blueprints, ordered to match how Amazon DataZone stores and returns
  # environment configurations: ON_CREATE (deployment_order 1) before ON_DEMAND, each
  # group sorted alphabetically for stability.
  #
  # This ordering is important: the awscc provider correlates the API's computed values
  # (resolved parameter overrides, generated ids) back to the configured list entries
  # BY POSITION. DataZone groups configurations by deployment order, so if we sent them
  # in a different order (e.g. pure alphabetical) the provider would attribute one
  # configuration's parameter overrides to the wrong configuration — which previously
  # caused Redshift overrides to land on the QuickSight configuration and fail with
  # "parameter(s) are not present in the blueprint".
  non_tooling_on_create = sort([for name in keys(var.blueprints) : name if name != "Tooling" && var.blueprints[name].deployment_mode == "ON_CREATE"])
  non_tooling_on_demand = sort([for name in keys(var.blueprints) : name if name != "Tooling" && var.blueprints[name].deployment_mode == "ON_DEMAND"])
  non_tooling_names     = concat(local.non_tooling_on_create, local.non_tooling_on_demand)

  # Build environment_configurations: Tooling is always deployment_order 0, other
  # ON_CREATE blueprints are deployment_order 1, and ON_DEMAND blueprints have no
  # deployment order (omitted).
  environment_configurations = concat(
    # Tooling — always first, deployment_order 0
    [{
      name                     = "Tooling"
      environment_blueprint_id = local.blueprint_ids["Tooling"]
      // description and deployment mode always set by default
      description      = "Configuration for the Tooling"
      deployment_mode  = "ON_CREATE"
      deployment_order = 0
      aws_account = {
        aws_account_id = local.tooling_account_id
      }
      aws_region = {
        region_name = local.region
      }
      configuration_parameters = {
        # parameter_overrides is optional+computed and DataZone normalizes an empty
        # list to null on read. Sending an explicit [] therefore produces a perpetual
        # in-place diff (config [] vs refreshed null) on every apply. So we emit the
        # list ONLY when there are overrides, and null otherwise. Deterministic
        # ordering (see non_tooling_names) keeps each configuration's overrides
        # correlated to the right position, so this no longer risks re-sending one
        # configuration's overrides on another.
        parameter_overrides = length(try(var.blueprints["Tooling"].parameter_overrides, {})) > 0 ? [
          for k, v in var.blueprints["Tooling"].parameter_overrides : {
            name        = k
            value       = v.value
            is_editable = v.is_editable
          }
        ] : null
      }
    }],
    # Other blueprints — ON_CREATE gets deployment_order 1, ON_DEMAND has none
    [for name in local.non_tooling_names : {
      name                     = name
      environment_blueprint_id = local.blueprint_ids[name]
      description              = var.blueprints[name].description
      deployment_mode          = var.blueprints[name].deployment_mode
      deployment_order         = var.blueprints[name].deployment_mode == "ON_CREATE" ? 1 : null
      aws_account = {
        aws_account_id = var.blueprints[name].account_id != null ? var.blueprints[name].account_id : local.account_id
      }
      aws_region = {
        region_name = var.blueprints[name].region != null ? var.blueprints[name].region : local.region
      }
      configuration_parameters = {
        # Emit overrides only when present; null otherwise (see Tooling note above)
        # to avoid the empty-list-vs-null perpetual diff.
        parameter_overrides = length(var.blueprints[name].parameter_overrides) > 0 ? [
          for k, v in var.blueprints[name].parameter_overrides : {
            name        = k
            value       = v.value
            is_editable = v.is_editable
          }
        ] : null
      }
    }]
  )
  effective_domain_unit_id = var.domain_unit_id != null ? var.domain_unit_id : data.aws_datazone_domain.main.root_domain_unit_id
}

resource "awscc_datazone_project_profile" "this" {
  domain_identifier          = var.domain_id
  name                       = var.name
  description                = var.description
  status                     = var.status
  domain_unit_identifier     = local.effective_domain_unit_id
  environment_configurations = local.environment_configurations

  lifecycle {
    precondition {
      condition     = !contains(keys(local.validated_blueprint_ids), "Tooling") || contains(data.awscc_datazone_environment_blueprint_configuration.this["Tooling"].enabled_regions, local.region)
      error_message = "Tooling blueprint is not configured for this domain in the current region (${local.region}). Enable the Tooling blueprint before creating a project profile."
    }

    precondition {
      condition = alltrue([
        for name in local.non_tooling_names :
        length(data.awscc_datazone_environment_blueprint_configuration.this[name].enabled_regions) > 0
        if contains(keys(local.validated_blueprint_ids), name)
      ])
      error_message = "One or more blueprints are not configured for this domain. Ensure all blueprints in var.blueprints that are built in this account are enabled via the blueprint module before creating a project profile."
    }
  }
}
