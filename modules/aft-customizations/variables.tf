# Copyright Amazon.com, Inc. or its affiliates. All rights reserved.
# SPDX-License-Identifier: Apache-2.0
#
variable "aft_config_backend_kms_key_id" {
  type = string
}

variable "aft_kms_key_id" {
  type = string
}

variable "aft_kms_key_arn" {
  type = string
}

variable "aft_tf_s3_bucket_ssm_path" {
  type = string
}

variable "aft_tf_backend_region_ssm_path" {
  type = string
}

variable "aft_tf_kms_key_id_ssm_path" {
  type = string
}

variable "aft_tf_ddb_table_ssm_path" {
  type = string
}

variable "aft_tf_version_ssm_path" {
  type = string
}

variable "aft_tf_checksum_algorithm_ssm_path" {
  type = string
}

variable "aft_tf_checksum_ssm_path" {
  type = string
}

variable "terraform_lockfile_enforcement" {
  type = bool
}

variable "terraform_create_pipeline_lock_file" {
  type = string
}

variable "aft_tf_aws_customizations_module_url_ssm_path" {
  type = string
}

variable "aft_tf_aws_customizations_module_git_ref_ssm_path" {
  type = string
}

variable "aft_common_layer_arn" {
  type = string
}

variable "cloudwatch_log_group_retention" {
  type = string
}

variable "cloudwatch_log_group_enable_cmk_encryption" {
  type = bool
}

variable "aft_sns_topic_arn" {
  type = string
}

variable "aft_failure_sns_topic_arn" {
  type = string
}

variable "account_request_table_name" {
  type = string
}

variable "request_metadata_table_name" {
  type = string
}

variable "terraform_distribution" {
  type = string
}

variable "aft_config_backend_table_id" {
  type = string
}

variable "aft_config_backend_bucket_id" {
  type = string
}

variable "aft_vpc_id" {
  type    = string
  default = null
}

variable "aft_vpc_private_subnets" {
  type    = list(string)
  default = null
}

variable "aft_vpc_default_sg" {
  type    = list(string)
  default = null
}

variable "maximum_concurrent_customizations" {
  type = number
}

variable "invoke_account_provisioning_sfn_arn" {
  type = string
}

variable "customizations_archive_path" {
  type = string
}

variable "customizations_archive_hash" {
  type = string
}

variable "global_codebuild_timeout" {
  type = number
}

variable "lambda_runtime_python_version" {
  type = string
}

variable "aft_enable_vpc" {
  type = bool
}

variable "codebuild_compute_type" {
  type = string
}

variable "sns_topic_enable_cmk_encryption" {
  type = bool
}

variable "sfn_s3_bucket_object_expiration_days" {
  type = number
}


variable "customizations_audit_table_name" {
  type = string
}

variable "customizations_audit_table_arn" {
  type = string
}

variable "aft_plan_output_retention_days" {
  type = number
}

variable "aft_framework_repo_codecommit_arn" {
  description = "ARN of the CodeCommit repository in aft_framework_repo_url, or an empty string when the framework repo isn't in CodeCommit."
  type        = string
  default     = ""
}
