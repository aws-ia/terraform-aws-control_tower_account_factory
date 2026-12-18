# Copyright Amazon.com, Inc. or its affiliates. All rights reserved.
# SPDX-License-Identifier: Apache-2.0
#
#########################################
# Control Tower Core Account Parameters
#########################################
variable "ct_management_account_id" {
  description = "Control Tower Management Account Id"
  type        = string
  validation {
    condition     = can(regex("^\\d{12}$", var.ct_management_account_id))
    error_message = "Variable var: ct_management_account_id is not valid."
  }
}
variable "log_archive_account_id" {
  description = "Log Archive Account Id"
  type        = string
  validation {
    condition     = can(regex("^\\d{12}$", var.log_archive_account_id))
    error_message = "Variable var: log_archive_account_id is not valid."
  }
}
variable "audit_account_id" {
  description = "Audit Account Id"
  type        = string
  validation {
    condition     = can(regex("^\\d{12}$", var.audit_account_id))
    error_message = "Variable var: audit_account_id is not valid."
  }
}

#########################################
# General AFT Vars
#########################################

variable "aft_framework_repo_url" {
  description = "Git repo URL where the AFT framework should be sourced from"
  default     = "https://github.com/aws-ia/terraform-aws-control_tower_account_factory.git"
  type        = string
  validation {
    condition     = length(var.aft_framework_repo_url) > 0
    error_message = "Variable var: aft_framework_repo_url cannot be empty."
  }
}

variable "aft_framework_repo_git_ref" {
  description = "Git branch from which the AFT framework should be sourced from"
  default     = null
  type        = string
}

variable "aft_management_account_id" {
  description = "AFT Management Account ID"
  type        = string
  validation {
    condition     = can(regex("^\\d{12}$", var.aft_management_account_id))
    error_message = "Variable var: aft_management_account_id is not valid."
  }
}

variable "ct_home_region" {
  description = "The region from which this module will be executed. This MUST be the same region as Control Tower is deployed."
  type        = string
  validation {
    condition     = can(regex("(us(-gov)?|ap|ca|cn|eu|sa|me|af|il)-(central|(north|south)?(east|west)?)-\\d", var.ct_home_region)) || can(regex("eusc-[a-z]{2}-(central|(north|south)?(east|west)?)-\\d", var.ct_home_region))
    error_message = "Variable var: region is not valid."
  }
}

variable "cloudwatch_log_group_retention" {
  description = "Amount of days to keep CloudWatch Log Groups for Lambda functions. 0 = Never Expire"
  type        = string
  default     = "0"
  validation {
    condition     = contains(["1", "3", "5", "7", "14", "30", "60", "90", "120", "150", "180", "365", "400", "545", "731", "1827", "3653", "0"], var.cloudwatch_log_group_retention)
    error_message = "Valid values for var: cloudwatch_log_group_retention are (1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1827, 3653, and 0)."
  }
}

variable "cloudwatch_log_group_enable_cmk_encryption" {
  type        = bool
  description = "Flag toggling CloudWatch Log Groups encryption by using the AFT customer managed key stored in KMS. Additional charges apply. Otherwise, logs will use CloudWatch managed server-side encryption."
  default     = false
}

variable "backup_recovery_point_retention" {
  description = "Number of days to keep backup recovery points in AFT DynamoDB tables. Default = Never Expire"
  type        = number
  default     = null
  validation {
    condition     = var.backup_recovery_point_retention == null ? true : (var.backup_recovery_point_retention >= 1 && var.backup_recovery_point_retention <= 36500)
    error_message = "Value must be between 1 and 36500."
  }
}

variable "backup_schedule" {
  description = "Cron expression for the DynamoDB backup schedule. Default = hourly"
  type        = string
  default     = "cron(0 * * * ? *)"
  validation {
    condition     = can(regex("^(cron|rate)\\(", var.backup_schedule))
    error_message = "Value must be a valid AWS cron or rate expression (e.g. \"cron(0 * * * ? *)\" or \"rate(1 hour)\")."
  }
}
variable "log_archive_bucket_object_expiration_days" {
  description = "Amount of days to keep the objects stored in the AFT logging bucket"
  type        = number
  default     = 365
  validation {
    condition     = var.log_archive_bucket_object_expiration_days > 0
    error_message = "Log_archive_bucket_object_expiration_days must be an integer greater than 0."
  }
}

variable "aft_backend_bucket_access_logs_object_expiration_days" {
  description = "Amount of days to keep the objects stored in the access logs bucket for AFT backend buckets"
  type        = number
  default     = 365
  validation {
    condition     = var.aft_backend_bucket_access_logs_object_expiration_days > 0
    error_message = "Aft_backend_bucket_access_logs_object_expiration_days must be an integer greater than 0."
  }
}

variable "sfn_s3_bucket_object_expiration_days" {
  description = "Amount of days to keep the objects stored in the CodePipeline bucket for AFT Step Functions"
  type        = number
  default     = 90
}

variable "aft_plan_output_retention_days" {
  description = "Number of days to retain plan output files in the plan output S3 bucket before automatic expiration"
  type        = number
  default     = 30
}

variable "maximum_concurrent_customizations" {
  description = "Maximum number of customizations/pipelines to run at once"
  type        = number
  default     = 5
  validation {
    condition     = var.maximum_concurrent_customizations > 0
    error_message = "Maximum_concurrent_customizations must be greater than 0."
  }
}

variable "aft_vpc_endpoints" {
  type        = bool
  description = "Flag turning VPC endpoints on/off for AFT VPC"
  default     = true
  validation {
    condition     = contains([true, false], var.aft_vpc_endpoints)
    error_message = "Valid values for var: aft_vpc_endpoints are (true, false)."
  }
}

variable "concurrent_account_factory_actions" {
  description = "Maximum number of accounts that can be provisioned in parallel. The account request processor runs every 5 minutes, starts at most one account request per run, and starts none while the limit is reached. With service_catalog, the limit applies to the Control Tower enabled baselines (AWSControlTowerBaseline) in UNDER_CHANGE status. With organizations, it applies to the running executions of the aft-organizations-account-provisioning Step Function."
  type        = number
  default     = 5
  validation {
    condition     = var.concurrent_account_factory_actions > 0
    error_message = "Maximum_concurrent_accounts_being_provisioned must be greater than 0."
  }
}

variable "global_codebuild_timeout" {
  type        = number
  description = "Codebuild build timeout"
  default     = 60
  validation {
    condition = (
      var.global_codebuild_timeout >= 5 &&
      var.global_codebuild_timeout <= 480
    )
    error_message = "Codebuild build timeout must be between 5 and 480 minutes."
  }
}

variable "tags" {
  description = "Map of tags to apply to resources deployed by AFT."
  type        = map(any)
  default     = null
}

#########################################
# AFT Feature Flags
#########################################

variable "aft_feature_cloudtrail_data_events" {
  description = "Feature flag toggling CloudTrail data events on/off"
  type        = bool
  default     = false
  validation {
    condition     = contains([true, false], var.aft_feature_cloudtrail_data_events)
    error_message = "Valid values for var: aft_feature_cloudtrail_data_events are (true, false)."
  }
}
variable "aft_feature_enterprise_support" {
  description = "Feature flag toggling Enterprise Support enrollment on/off"
  type        = bool
  default     = false
  validation {
    condition     = contains([true, false], var.aft_feature_enterprise_support)
    error_message = "Valid values for var: aft_feature_enterprise_support are (true, false)."
  }
}

variable "aft_feature_delete_default_vpcs_enabled" {
  description = "Feature flag toggling deletion of default VPCs on/off. Acts on the AFT management account only: when the account provisioning framework runs for an account, AFT deletes the AFT management account's default VPCs in the Regions enabled for that account. To delete the default VPCs of accounts created with the organizations vending method, use aft_feature_delete_vended_account_default_vpcs_enabled."
  type        = bool
  default     = false
  validation {
    condition     = contains([true, false], var.aft_feature_delete_default_vpcs_enabled)
    error_message = "Valid values for var: aft_feature_delete_default_vpcs_enabled are (true, false)."
  }
}

variable "aft_customization_triggers" {
  description = "List of customization trigger tokens. When non-empty, matching events trigger customization re-execution with provisioning bypass. Valid tokens: account_move. Per-account opt-out via account_skip_customization_triggers attribute in aft-request."
  type        = list(string)
  default     = []
  validation {
    condition     = alltrue([for t in var.aft_customization_triggers : contains(["account_move"], t)])
    error_message = "Valid values for var: aft_customization_triggers are: account_move."
  }
}

#########################################
# AFT Customer VCS Variables
#########################################


variable "vcs_provider" {
  description = "Customer VCS Provider - valid inputs are codecommit, bitbucket, github, githubenterprise, gitlab, or gitLab self-managed"
  type        = string
  default     = "codecommit"
  validation {
    condition     = contains(["codecommit", "bitbucket", "github", "githubenterprise", "gitlab", "gitlabselfmanaged", "azuredevops"], var.vcs_provider)
    error_message = "Valid values for var: vcs_provider are (codecommit, bitbucket, github, githubenterprise, gitlab, gitlabselfmanaged, azuredevops)."
  }
}

variable "github_enterprise_url" {
  description = "GitHub enterprise URL, if GitHub Enterprise is being used"
  type        = string
  default     = "null"
}
variable "gitlab_selfmanaged_url" {
  description = "GitLab SelfManaged URL, if GitLab SelfManaged is being used"
  type        = string
  default     = "null"
}
variable "account_request_repo_name" {
  description = "Repository name for the account request files. For non-CodeCommit repos, name should be in the format of Org/Repo"
  type        = string
  default     = "aft-account-request"
  validation {
    condition     = length(var.account_request_repo_name) > 0
    error_message = "Variable var: account_request_repo_name cannot be empty."
  }
}

variable "account_request_repo_branch" {
  description = "Branch to source account request repo from"
  type        = string
  default     = "main"
  validation {
    condition     = length(var.account_request_repo_branch) > 0
    error_message = "Variable var: account_request_repo_branch cannot be empty."
  }
}

variable "global_customizations_repo_name" {
  description = "Repository name for the global customization files. For non-CodeCommit repos, name should be in the format of Org/Repo"
  type        = string
  default     = "aft-global-customizations"
  validation {
    condition     = length(var.global_customizations_repo_name) > 0
    error_message = "Variable var: global_customizations_repo_name cannot be empty."
  }
}

variable "global_customizations_repo_branch" {
  description = "Branch to source global customizations repo from"
  type        = string
  default     = "main"
  validation {
    condition     = length(var.global_customizations_repo_branch) > 0
    error_message = "Variable var: global_customizations_repo_branch cannot be empty."
  }
}

variable "account_customizations_repo_name" {
  description = "Repository name for the account customizations files. For non-CodeCommit repos, name should be in the format of Org/Repo"
  type        = string
  default     = "aft-account-customizations"
  validation {
    condition     = length(var.account_customizations_repo_name) > 0
    error_message = "Variable var: account_customizations_repo_name cannot be empty."
  }
}

variable "account_customizations_repo_branch" {
  description = "Branch to source account customizations repo from"
  type        = string
  default     = "main"
  validation {
    condition     = length(var.account_customizations_repo_branch) > 0
    error_message = "Variable var: account_customizations_repo_branch cannot be empty."
  }
}

variable "account_provisioning_customizations_repo_name" {
  description = "Repository name for the account provisioning customizations files. For non-CodeCommit repos, name should be in the format of Org/Repo"
  type        = string
  default     = "aft-account-provisioning-customizations"
  validation {
    condition     = length(var.account_provisioning_customizations_repo_name) > 0
    error_message = "Variable var: account_provisioning_customizations_repo_name cannot be empty."
  }
}

variable "account_provisioning_customizations_repo_branch" {
  description = "Branch to source account provisioning customization files"
  type        = string
  default     = "main"
  validation {
    condition     = length(var.account_provisioning_customizations_repo_branch) > 0
    error_message = "Variable var: account_provisioning_customizations_repo_branch cannot be empty."
  }
}

#########################################
# AFT Terraform Distribution Variables
#########################################

variable "terraform_version" {
  description = "Terraform version being used for AFT"
  type        = string
  default     = "1.6.1"
  validation {
    condition     = can(regex("\\bv?\\d+(\\.\\d+)+[\\-\\w]*\\b", var.terraform_version))
    error_message = "Invalid value for var: terraform_version."
  }
}

variable "terraform_distribution" {
  description = "Terraform distribution being used for AFT - valid values are oss, tfc, or tfe"
  type        = string
  default     = "oss"
  validation {
    condition     = contains(["oss", "tfc", "tfe"], var.terraform_distribution)
    error_message = "Valid values for var: terraform_distribution are (oss, tfc, tfe)."
  }
}

variable "terraform_checksum_algorithm" {
  description = "Hash algorithm used to verify the Terraform CLI zip that AFT CodeBuild projects download - valid values are sha256 or sha512. Set together with terraform_checksum; leave both empty to skip the check"
  type        = string
  default     = ""
  validation {
    condition     = contains(["", "sha256", "sha512"], var.terraform_checksum_algorithm)
    error_message = "Valid values for var: terraform_checksum_algorithm are (sha256, sha512), or empty."
  }
}

variable "terraform_checksum" {
  description = "Expected hex digest of `terraform_<terraform_version>_linux_amd64.zip` for terraform_checksum_algorithm. For sha256, use the value from HashiCorp's `terraform_<terraform_version>_SHA256SUMS` file. Set together with terraform_checksum_algorithm"
  type        = string
  default     = ""
  validation {
    condition     = var.terraform_checksum == "" || can(regex("^([0-9a-f]{64}|[0-9a-f]{128})$", var.terraform_checksum))
    error_message = "Variable var: terraform_checksum must be a lowercase hex SHA-256 (64 characters) or SHA-512 (128 characters) digest, or empty."
  }
}

variable "terraform_lockfile_enforcement" {
  description = "Fail the account request, account provisioning customizations, global customizations and account customizations builds when a Terraform directory (`terraform`, or `<customization>/terraform` in account customizations) has no committed `.terraform.lock.hcl`, and run `terraform init -lockfile=readonly` (with tfc or tfe, AFT only checks that the file exists and uploads it). Repositories created from AFT templates before this input list `.terraform.lock.hcl` in `.gitignore`: remove that line and commit the lock files before turning this on. To create a lock file, copy `aft-providers.jinja` to a temporary `.tf` file, then run `terraform init -backend=false` and `terraform providers lock -platform=linux_amd64`, adding `-platform` for other platforms you use; without `linux_amd64` checksums the build fails. It guards against provider changes from the registry, not against commits to these repositories or principals that can start or update the AFT CodeBuild projects. aft-create-pipeline is covered by terraform_create_pipeline_lock_file"
  type        = bool
  default     = false
  nullable    = false
}

variable "terraform_create_pipeline_lock_file" {
  description = "Content of the `.terraform.lock.hcl` for the aft-create-pipeline CodeBuild project, for example `file(\"aft-create-pipeline.terraform.lock.hcl\")`; independent of terraform_lockfile_enforcement. When set, that project checks the stored file against its SHA-256 and runs `terraform init -lockfile=readonly`, with every terraform_distribution; when empty, it resolves providers from the registry. To create it, copy `aft-providers.jinja` to a temporary `.tf` file in `sources/aft-customizations-common/templates/customizations_pipeline` at the AFT version you deploy (aft_framework_repo_git_ref), then run `terraform init -backend=false` and `terraform providers lock -platform=linux_amd64` (always include `linux_amd64`). Regenerate it when an AFT upgrade changes that template's provider constraints. The stored S3 object gets AFT's tags, so tags can have at most 9 entries when this is set"
  type        = string
  default     = ""
  nullable    = false
  validation {
    condition     = var.terraform_create_pipeline_lock_file == "" || can(regex("provider \"", var.terraform_create_pipeline_lock_file))
    error_message = "terraform_create_pipeline_lock_file must be empty or the content of a .terraform.lock.hcl file."
  }
}

variable "tf_backend_secondary_region" {
  default     = ""
  type        = string
  description = "AFT creates a backend for state tracking for its own state as well as OSS cases. The backend's primary region is the same as the AFT region, but this defines the secondary region to replicate to."
  validation {
    condition     = var.tf_backend_secondary_region == "" || can(regex("(us(-gov)?|ap|ca|cn|eu|sa|me|af)-(central|(north|south)?(east|west)?)-\\d", var.tf_backend_secondary_region)) || can(regex("eusc-[a-z]{2}-(central|(north|south)?(east|west)?)-\\d", var.tf_backend_secondary_region))
    error_message = "Variable var: tf_backend_secondary_region is not valid."
  }
}

# Non-OSS Variables
variable "terraform_token" {
  type        = string
  description = "Terraform token for Cloud or Enterprise"
  default     = "null" # Non-sensitive default value #tfsec:ignore:general-secrets-no-plaintext-exposure
  sensitive   = true
  validation {
    condition     = length(var.terraform_token) > 0
    error_message = "Variable var: terraform_token cannot be empty."
  }
}

variable "terraform_org_name" {
  type        = string
  description = "Organization name for Terraform Cloud or Enterprise"
  default     = "null"
  validation {
    condition     = length(var.terraform_org_name) > 0
    error_message = "Variable var: terraform_org_name cannot be empty."
  }
}

variable "terraform_project_name" {
  type        = string
  description = "Project name for Terraform Cloud or Enterprise - project must exist before deployment"
  default     = "Default Project"
  validation {
    condition     = length(var.terraform_project_name) > 0
    error_message = "Variable var: terraform_project_name cannot be empty."
  }
}

variable "account_request_workspace_name" {
  type        = string
  description = "Workspace name to use for the account request operation in Terraform Cloud or Enterprise. Note: changing this value for an existing deployment creates a new workspace and orphans the old one - it is not an in-place rename."
  default     = "ct-aft-account-request"
  validation {
    condition     = can(regex("^[a-zA-Z0-9_-]{1,90}$", var.account_request_workspace_name))
    error_message = "Variable var: account_request_workspace_name may only contain letters, numbers, dashes, and underscores and must be between 1 and 90 characters."
  }
}

variable "account_provisioning_customizations_workspace_name" {
  type        = string
  description = "Workspace name to use for the account provisioning customizations operation in Terraform Cloud or Enterprise. Note: changing this value for an existing deployment creates a new workspace and orphans the old one - it is not an in-place rename."
  default     = "ct-aft-account-provisioning-customizations"
  validation {
    condition     = can(regex("^[a-zA-Z0-9_-]{1,90}$", var.account_provisioning_customizations_workspace_name))
    error_message = "Variable var: account_provisioning_customizations_workspace_name may only contain letters, numbers, dashes, and underscores and must be between 1 and 90 characters."
  }
}

variable "terraform_api_endpoint" {
  description = "API Endpoint for Terraform. Must be in the format of https://xxx.xxx."
  type        = string
  default     = "https://app.terraform.io/api/v2/"
  validation {
    condition     = length(var.terraform_api_endpoint) > 0
    error_message = "Variable var: terraform_api_endpoint cannot be empty."
  }
}

variable "terraform_oidc_integration" {
  description = "Enable HCP Terraform’s native OpenID Connect integration with AWS to get dynamic credentials for the AWS provider in your HCP Terraform runs"
  type        = bool
  default     = false
  validation {
    condition     = contains([true, false], var.terraform_oidc_integration)
    error_message = "Valid values for var: aft_feature_tfc_oidc are (true, false)."
  }
}

variable "terraform_oidc_aws_audience" {
  type        = string
  default     = "aws.workload.identity"
  description = "The audience value to use in run identity tokens for HCP dynamic credentials (OIDC). var.aft_feature_hcp_oidc must be set to true to enable OIDC."
  validation {
    condition     = can(regex("^([a-z0-9]+(-[a-z0-9]+)*\\.)+[a-z]{2,}$", var.terraform_oidc_aws_audience))
    error_message = "Variable var: terraform_oidc_aws_audience must be a valid FQDN."
  }
}

variable "terraform_oidc_hostname" {
  type        = string
  default     = "app.terraform.io"
  description = "The hostname of the TFC or TFE instance to use with AWS when configuring dynamic credentials (OIDC). var.aft_feature_hcp_oidc must be set to true to enable OIDC."
  validation {
    condition     = can(regex("^([a-z0-9]+(-[a-z0-9]+)*\\.)+[a-z]{2,}$", var.terraform_oidc_hostname))
    error_message = "Variable var: terraform_oidc_hostname must be a valid FQDN."
  }
}

#########################################
# AFT VPC Variables
#########################################
variable "aft_enable_vpc" {
  description = "Flag turning use of VPC on/off for AFT"
  type        = bool
  default     = true
  validation {
    condition     = contains([true, false], var.aft_enable_vpc)
    error_message = "Valid values for var: aft_enable_vpc are (true, false)."
  }
}

variable "aft_vpc_cidr" {
  type        = string
  description = "CIDR Block to allocate to the AFT VPC"
  default     = "192.168.0.0/22"
  validation {
    condition     = can(regex("^([0-9]{1,3}\\.){3}[0-9]{1,3}(\\/([0-9]|[1-2][0-9]|3[0-2]))?$", var.aft_vpc_cidr))
    error_message = "Variable var: aft_vpc_cidr value must be a valid network CIDR, x.x.x.x/y."
  }
}

variable "aft_vpc_private_subnet_01_cidr" {
  type        = string
  description = "CIDR Block to allocate to the Private Subnet 01"
  default     = "192.168.0.0/24"
  validation {
    condition     = can(regex("^([0-9]{1,3}\\.){3}[0-9]{1,3}(\\/([0-9]|[1-2][0-9]|3[0-2]))?$", var.aft_vpc_private_subnet_01_cidr))
    error_message = "Variable var: aft_vpc_private_subnet_01_cidr value must be a valid network CIDR, x.x.x.x/y."
  }
}

variable "aft_vpc_private_subnet_02_cidr" {
  type        = string
  description = "CIDR Block to allocate to the Private Subnet 02"
  default     = "192.168.1.0/24"
  validation {
    condition     = can(regex("^([0-9]{1,3}\\.){3}[0-9]{1,3}(\\/([0-9]|[1-2][0-9]|3[0-2]))?$", var.aft_vpc_private_subnet_02_cidr))
    error_message = "Variable var: aft_vpc_private_subnet_02_cidr value must be a valid network CIDR, x.x.x.x/y."
  }
}

variable "aft_vpc_public_subnet_01_cidr" {
  type        = string
  description = "CIDR Block to allocate to the Public Subnet 01"
  default     = "192.168.2.0/25"
  validation {
    condition     = can(regex("^([0-9]{1,3}\\.){3}[0-9]{1,3}(\\/([0-9]|[1-2][0-9]|3[0-2]))?$", var.aft_vpc_public_subnet_01_cidr))
    error_message = "Variable var: aft_vpc_public_subnet_01_cidr value must be a valid network CIDR, x.x.x.x/y."
  }
}

variable "aft_vpc_public_subnet_02_cidr" {
  type        = string
  description = "CIDR Block to allocate to the Public Subnet 02"
  default     = "192.168.2.128/25"
  validation {
    condition     = can(regex("^([0-9]{1,3}\\.){3}[0-9]{1,3}(\\/([0-9]|[1-2][0-9]|3[0-2]))?$", var.aft_vpc_public_subnet_02_cidr))
    error_message = "Variable var: aft_vpc_public_subnet_02_cidr value must be a valid network CIDR, x.x.x.x/y."
  }
}

variable "aft_customer_vpc_id" {
  type        = string
  description = "The VPC ID to deploy AFT resources in, if customer is providing an existing VPC. Only supported for new deployments."
  default     = null
}

variable "aft_customer_private_subnets" {
  type        = list(string)
  description = "A list of private subnets to deploy AFT resources in, if customer is providing an existing VPC. Only supported for new deployments."
  default     = []
}

variable "aft_codebuild_compute_type" {
  type        = string
  description = "The CodeBuild compute type that build projects will use."
  default     = "BUILD_GENERAL1_MEDIUM"
  validation {
    condition     = can(regex("^BUILD_", var.aft_codebuild_compute_type))
    error_message = "aft_codebuild_compute_type value should start with `BUILD_`"
  }
}

variable "sns_topic_enable_cmk_encryption" {
  type        = bool
  description = "Flag toggling SNS topics encryption by using the AFT Customer managed key stored in KMS. Additional charges apply. Otherwise the SNS topics are encrypted using the AWS-managed KMS key."
  default     = false
}

#########################################
# AFT Metrics Reporting Variables
#########################################

variable "aft_metrics_reporting" {
  description = "Flag toggling reporting of operational metrics"
  type        = bool
  default     = true
  validation {
    condition     = contains([true, false], var.aft_metrics_reporting)
    error_message = "Valid values for var: aft_metrics_reporting are (true, false)."
  }
}

variable "aft_plan_output_export_enabled" {
  description = "When true, plan-only runs on the HCP Terraform path export plan JSON output to the S3 plan output bucket. When false (default), plan output is only available in the HCP Terraform UI."
  type        = bool
  default     = false
}

#########################################
# AFT Account Vending Method
#########################################

variable "account_vending_method" {
  description = "Method AFT uses to vend accounts. \"service_catalog\" provisions and updates accounts through AWS Control Tower Account Factory in AWS Service Catalog; the plan fails if Service Catalog is not available in ct_home_region. \"organizations\" creates accounts with AWS Organizations, moves them into their managed OU and waits for Control Tower auto-enrollment to enroll them, in the aft-organizations-account-provisioning Step Function. It needs a landing zone that is ACTIVE with auto-enrollment on, and managed OUs registered with Control Tower. Written to SSM /aft/config/account-vending-method."
  type        = string
  default     = "service_catalog"
  validation {
    condition     = contains(["service_catalog", "organizations"], var.account_vending_method)
    error_message = "Valid values for var: account_vending_method are (service_catalog, organizations)."
  }
}

variable "aft_organizations_provisioning_timeout_seconds" {
  description = "Organizations vending method only. TimeoutSeconds of the aft-organizations-account-provisioning Step Function: how long one account request may take, including the wait for Control Tower to enroll the account and apply its OU's controls. Raise it for organizations with many concurrent account moves, or OUs with many controls. Must be between 5400 and 86400."
  type        = number
  default     = 7200
  validation {
    condition     = var.aft_organizations_provisioning_timeout_seconds >= 5400 && var.aft_organizations_provisioning_timeout_seconds <= 86400 && floor(var.aft_organizations_provisioning_timeout_seconds) == var.aft_organizations_provisioning_timeout_seconds
    error_message = "aft_organizations_provisioning_timeout_seconds must be a whole number of seconds between 5400 and 86400."
  }
}

variable "aft_feature_governance_validation" {
  description = "Organizations vending method only. When true, after the account is enrolled, a Step Function step compares the baselines and controls enabled on its OU with what the account inherited. Written to SSM /aft/config/feature/governance-validation-enabled."
  type        = bool
  default     = true
}

variable "governance_validation_mode" {
  description = "Organizations vending method only. What happens when governance validation finds a gap: \"warn\" logs it, publishes it to the AFT notifications topic and provisioning continues, \"fail\" fails the account request. Written to SSM /aft/config/governance-validation-mode."
  type        = string
  default     = "warn"
  validation {
    condition     = contains(["warn", "fail"], var.governance_validation_mode)
    error_message = "Valid values for var: governance_validation_mode are (warn, fail)."
  }
}

variable "aft_feature_delete_vended_account_default_vpcs_enabled" {
  description = "Organizations vending method only. When true, right after a new account is created and moved to its OU, before AFT waits for Control Tower to enroll it, a Step Function step deletes its default VPC in every Region the landing zone governs. Control Tower enables governed opt-in Regions for the account during enrollment: the step waits for them, up to 30 minutes after the Step Function execution started, and deletes their default VPCs once they are enabled. Regions it could not finish are named in a warning on the AFT notifications topic. Applies to newly created accounts only, not to updates of existing accounts. Independent of aft_feature_delete_default_vpcs_enabled, which covers the AFT management account. Written to SSM /aft/config/feature/delete-vended-account-default-vpcs-enabled."
  type        = bool
  default     = false
  validation {
    condition     = contains([true, false], var.aft_feature_delete_vended_account_default_vpcs_enabled)
    error_message = "Valid values for var: aft_feature_delete_vended_account_default_vpcs_enabled are (true, false)."
  }
}

variable "aft_vended_account_network" {
  description = "Organizations vending method only. VPC that AFT creates in each account it creates, with the same options as the Control Tower Account Factory network settings, which AFT does not read. regions: Regions to create it in, all governed Regions when empty; each must be governed by the landing zone, which AFT checks before it creates the account. cidr: IPv4 VPC CIDR from /16 to /24 inside 10.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16 or 100.64.0.0/10, the same in every account and Region. availability_zones: 2 or 3 (AFT uses 2 in us-west-1 and eusc-de-east-1). private_subnets_per_az: 0 to 2. public_subnets: adds a public subnet per AZ with an internet gateway and NAT gateways. AFT creates the VPC as AWSControlTowerExecution, which the Control Tower control that disallows VPC internet access exempts, as it does for Account Factory; VPC block public access still applies. Only new accounts get the VPC; a failed VPC stack fails the account request. Null turns it off. Written to SSM /aft/config/vended-account-network."
  type = object({
    regions                = optional(list(string), [])
    cidr                   = optional(string, "172.31.0.0/16")
    availability_zones     = optional(number, 3)
    private_subnets_per_az = optional(number, 1)
    public_subnets         = optional(bool, false)
  })
  default = null
  validation {
    condition = var.aft_vended_account_network == null || try(
      can(cidrnetmask(var.aft_vended_account_network.cidr)) &&
      cidrhost(var.aft_vended_account_network.cidr, 0) == split("/", var.aft_vended_account_network.cidr)[0] &&
      tonumber(split("/", var.aft_vended_account_network.cidr)[1]) >= 16 &&
      tonumber(split("/", var.aft_vended_account_network.cidr)[1]) <= 24 &&
      anytrue([
        cidrhost("${split("/", var.aft_vended_account_network.cidr)[0]}/8", 0) == "10.0.0.0",
        cidrhost("${split("/", var.aft_vended_account_network.cidr)[0]}/12", 0) == "172.16.0.0",
        cidrhost("${split("/", var.aft_vended_account_network.cidr)[0]}/16", 0) == "192.168.0.0",
        cidrhost("${split("/", var.aft_vended_account_network.cidr)[0]}/10", 0) == "100.64.0.0",
      ]),
    false)
    error_message = "aft_vended_account_network.cidr must be an IPv4 network address from /16 to /24 inside 10.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16 or 100.64.0.0/10, for example 10.0.0.0/16."
  }
  validation {
    condition     = var.aft_vended_account_network == null || try(contains([2, 3], var.aft_vended_account_network.availability_zones), false)
    error_message = "aft_vended_account_network.availability_zones must be 2 or 3."
  }
  validation {
    condition     = var.aft_vended_account_network == null || try(contains([0, 1, 2], var.aft_vended_account_network.private_subnets_per_az), false)
    error_message = "aft_vended_account_network.private_subnets_per_az must be 0, 1 or 2."
  }
  validation {
    condition     = var.aft_vended_account_network == null || try(var.aft_vended_account_network.public_subnets || var.aft_vended_account_network.private_subnets_per_az > 0, false)
    error_message = "aft_vended_account_network needs public_subnets or at least one private subnet per AZ."
  }
}
