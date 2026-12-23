# Changelog

## [Unreleased]

## [v0.3.0]

### Added

- AWS user agent (`provider_meta "aws"`) so API calls made by this module are attributed to it.
- `CHANGELOG.md`.

### Changed

- Repository moved to the ABP v2 layout: template CI and publication workflows, `.github/CODEOWNERS`,
  `AUTHOR_GUIDE.md`, `Makefile`, `.config/.tflint.hcl`, entrypoint helpers and pre-commit hooks. The
  ABP v1 files (`.project_automation/`, `.project_config.yml`, `.copier-answers.yml`, `.config/.tfsec*`,
  root `CODEOWNERS`) and the `version-bump` workflow are removed.
- The root `terraform {}` block moved from `versions.tf` to `providers.tf`; provider constraints are
  unchanged.
- `terraform fmt` applied to the root `variables.tf` and the `project` and
  `policy-grant-create-project` submodules (whitespace only).

## [v0.2.1]

### Changed

- Users and groups no longer need a domain profile before they are added to a project.
- `version-bump` workflow added.

## [v0.2.0]

### Added

- IAM domain features (domain execution, service and blueprint roles) as deployable submodule
  resources.

## [v0.1.0]

### Added

- Initial release: SageMaker Unified Studio domain, blueprint, project profile, project, policy grant
  and project membership modules, with the `quick-setup` and
  `domain-management-and-bring-your-own-role` examples.
