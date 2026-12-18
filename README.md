# AWS Control Tower Account Factory for Terraform
AWS Control Tower Account Factory for Terraform (AFT) follows a GitOps model to automate the processes of account provisioning and account updating in AWS Control Tower. You'll create an *account request* Terraform file, which provides the necessary input that triggers the AFT workflow for account provisioning.

For more information on AFT, see [Overview of AWS Control Tower Account Factory for Terraform](https://docs.aws.amazon.com/controltower/latest/userguide/aft-overview.html)

## Getting started

This guide is intended for administrators of AWS Control Tower environments who wish to set up Account Factory for Terraform (AFT) in their environment. It describes how to set up an Account Factory for Terraform (AFT) environment with a new, dedicated AFT management account. This guide follows the deployment steps outlined in [Deploy AWS Control Tower Account Factory for Terraform (AFT)](https://docs.aws.amazon.com/controltower/latest/userguide/aft-getting-started.html)

## Configure and launch your AWS Control Tower Account Factory for Terraform

Five steps are required to configure and launch your AFT environment.

**Step 1**: Launch your AWS Control Tower landing zone

Before launching AFT, you must have a working AWS Control Tower landing zone in your AWS account. You will configure and launch AFT from the AWS Control Tower management account.

**Step 2**: Create a new organizational unit for AFT (recommended)

We recommend that you create a separate OU in your AWS Organization, where you will deploy the AFT management account. Create an OU through your AWS Control Tower management account. For instructions on how to create an OU, refer to Create an organization in the AWS Organizations User Guide.

**Step 3**: Provision the AFT management account

AFT requires a separate AWS account to manage and orchestrate its own requests. From the AWS Control Tower management account that's associated with your AWS Control Tower landing zone, you'll provision this account for AFT.

To provision the AFT management account, see [Provisioning Account Factory Accounts With AWS Service Catalog](https://docs.aws.amazon.com/controltower/latest/userguide/provision-as-end-user.html). When specifying an OU, be sure to select the OU you created in Step 2. When specifying a name, use "AFT-Management".

Note: It can take up to 30 minutes for the account to be fully provisioned. Validate that you have access to the AFT management account.

**Step 4**: Ensure that the Terraform environment is available for deployment

This step assumes that you are experienced with Terraform, and that you have procedures in place for executing Terraform. AFT supports Terraform versions 1.6.1 and later, up to but not including 2.0.0.

**Step 5**: Call the Account Factory for Terraform module to deploy AFT

The Account Factory for Terraform module must be called while you are authenticated with AdministratorAccess credentials in your AWS Control Tower management account.

AWS Control Tower, through the AWS Control Tower management account, vends a Terraform module that establishes all infrastructure necessary to orchestrate your AWS Control Tower account factory requests. You can view that module in the AFT repository.

Refer to the module’s README file for information about the input required to run the module and deploy AFT.

If you have established pipelines for managing Terraform in your environment, you can integrate this module into your existing workflow. Otherwise, run the module from any environment that is authenticated with the required credentials.

> Note: The AFT Terraform module does not manage a backend Terraform state. Be sure to preserve the Terraform state file that’s generated, after applying the module, or set up a Terraform backend using Amazon S3 and DynamoDB.

Certain input variables may contain sensitive values, such as a private ssh key or Terraform token. These values may be viewable as plain text in Terraform state file, depending on your deployment method. It is your responsibility to protect the Terraform state file, which may contain sensitive data. See the Terraform documentation

for more information.

> Note: Deploying AFT through the Terraform module requires several minutes. Initial deployment may require up to 30 minutes. As a best practice, use AWS Security Token Service (STS) credentials and ensure that the credentials have a timeout sufficient for a full deployment, because a timeout causes the deployment to fail. The minimum timeout for AWS STS credentials is 60 minutes or more. Alternatively, you can leverage any IAM user that has AdministratorAccess permissions in the AWS Control Tower management account.

## Organizations vending method

AFT vends accounts with one of two methods, set by the `account_vending_method` input:

- `service_catalog` (default): AFT provisions and updates accounts through AWS Control Tower Account Factory in AWS Service Catalog.
- `organizations`: AFT creates accounts with AWS Organizations, moves them into their managed OU, and waits for AWS Control Tower auto-enrollment to enroll them.

The Organizations vending method doesn't use Service Catalog, so AFT can vend accounts in an AWS Control Tower home Region where Service Catalog is not available. With `service_catalog`, the Terraform plan fails in such a Region.

To use it, set `account_vending_method = "organizations"` when you call the AFT module in Step 5.

### Prerequisites

- The AWS Control Tower landing zone is `ACTIVE`, with automatic account enrollment turned on (the landing zone's `remediationTypes` includes `INHERITANCE_DRIFT`). While the landing zone is `PROCESSING` (an update or reset), AFT leaves account requests in the queue. In any other state, or with auto-enrollment off, the account request processor sends a notification to the AFT failure notifications topic and leaves the request in the queue. When the landing zone has IAM Identity Center access management enabled (`accessManagement.enabled` in its manifest), the `AWSControlTowerAdmin` role must also have the AWS managed policy `AWSControlTowerIdentityCenterManagementPolicy`. Without it, AFT accepts the role only if the role's policies allow every action in the policy's default version, which AFT checks with `iam:SimulatePrincipalPolicy`. Otherwise the account request processor sends a notification to the AFT failure notifications topic that names the policy and how to attach it, and leaves the request in the queue.
- The OU in each account request's `ManagedOrganizationalUnit` is registered with AWS Control Tower, or is a controls-only OU (enabled controls without an enabled baseline). It can't be the landing zone's Security OU or have `BackupBaseline` without `AWSControlTowerBaseline`, and its `AWSControlTowerBaseline` version must be compatible with the landing zone version, for example 5.0 on landing zone 4.0. Otherwise the request fails before AFT creates or moves the account. An update into a controls-only OU fails if the account has an enabled baseline, because moving it there removes its baselines (see [Update and move accounts](https://docs.aws.amazon.com/controltower/latest/userguide/updating-account-factory-accounts.html)), or if AFT can't assume the account's `AWSControlTowerExecution` role.

### How AFT provisions an account

The account request processor starts one execution of the `aft-organizations-account-provisioning` Step Function for each account request. For a new account, the execution:

1. Checks the managed OU, then calls Organizations `CreateAccount` and waits for it to finish.
2. Checks the landing zone again, and moves the account from the organization root into its managed OU. AWS Control Tower auto-enrollment then enrolls the account, or, in a controls-only OU, applies the OU's controls to it.
3. Deletes the account's default VPCs, when `aft_feature_delete_vended_account_default_vpcs_enabled` is `true`. If it can't delete them in every Region, AFT sends a warning to the AFT notifications topic and goes on. This step doesn't fail the request.
4. Waits until the account's baselines are complete and the OU's controls are on the account. A failed baseline or control fails the request. So does a moved account that AWS Control Tower hasn't started enrolling after 45 minutes without a baseline operation in progress in the organization. The 45 minutes count from the move, or from the start of this step if it starts more than 5 minutes after the move. In a controls-only OU, it waits for the OU's controls only, and the 45 minutes don't apply. If controls are still missing or `UNDER_CHANGE` 5 minutes before the execution times out, the wait ends, and step 5 reports them when `aft_feature_governance_validation` is `true`.
5. Compares the baselines and controls enabled on the OU with those the account inherited, when `aft_feature_governance_validation` is `true`. `governance_validation_mode` sets whether a gap fails the request.
6. Publishes an `aft.organizations` `CreateManagedAccount` event to the AFT event bus. AFT runs the account provisioning framework and the account customizations from this event, as it does from an AWS Control Tower event, and passes the event to your account provisioning customizations as `control_tower_event`.

For an update, the execution looks up the account by its email and moves it into its managed OU if it is in another OU. It then runs steps 4 and 5, and publishes an `aft.organizations` `UpdateManagedAccount` event.

When a step other than step 3 fails, or the execution runs longer than `aft_organizations_provisioning_timeout_seconds`, AFT sends one notification to the AFT failure notifications topic.

### Inputs for the Organizations vending method

These inputs apply to the Organizations vending method only: `aft_organizations_provisioning_timeout_seconds`, `aft_feature_governance_validation`, `governance_validation_mode` and `aft_feature_delete_vended_account_default_vpcs_enabled`. `concurrent_account_factory_actions` applies to both methods. The Inputs table below describes each of them.

## Next Steps:

Now that you have configured and deployed AWS Control Tower Account Factory for Terraform, follow the steps outlined in [Post-deployment steps](https://docs.aws.amazon.com/controltower/latest/userguide/aft-post-deployment.html) and [Provision accounts with AWS Control Tower Account Factory for Terraform](https://docs.aws.amazon.com/controltower/latest/userguide/taf-account-provisioning.html) to begin using your environment.

## Collection of Operational Metrics
As of version 1.6.0, AFT collects anonymous operational metrics to help AWS improve the quality and features of the solution. For more information, including how to disable this capability, please see the [documentation here](https://docs.aws.amazon.com/controltower/latest/userguide/aft-operational-metrics.html).

## Security Considerations

### HCP Terraform / Terraform Enterprise OIDC Workspace Governance

When you enable the HCP Terraform or Terraform Enterprise OIDC integration (`terraform_oidc_integration = true`), AFT configures the `AWSAFTAdmin` IAM role with a trust policy that allows any workspace within your configured TFC/TFE organization and project to assume the role via OIDC. The trust policy uses a `sub` claim condition scoped to your organization, project, and audience, but uses a wildcard (`workspace:*`) for the workspace name.

**Existing mitigations:**
- The trust policy is scoped to your specific TFC/TFE **organization**, **project**, and **audience** — only workspaces within the configured project can obtain credentials.
- The `AWSAFTAdmin` role is limited to `sts:AssumeRole` permissions only (to assume `AWSAFTExecution` and `AWSAFTService` roles). It has no direct permissions to access or modify AWS resources.

**Customer responsibility:**

> **Important:** Workspace governance within your configured TFC/TFE project is your responsibility. Any workspace created within the project specified by `terraform_project_name` can assume the `AWSAFTAdmin` role via OIDC. You should take the following steps to secure your environment:

- **Restrict workspace creation:** Limit who can create new workspaces within the TFC/TFE project used by AFT. Use [TFC/TFE team permissions](https://developer.hashicorp.com/terraform/cloud-docs/users-teams-organizations/permissions) to control workspace management access.
- **Audit workspace access:** Regularly review the workspaces in your AFT project to ensure only authorized workspaces exist.
- **Use a dedicated project:** Use a dedicated TFC/TFE project exclusively for AFT workspaces. Avoid sharing the project with unrelated workspaces.
- **Consider workspace-specific scoping (optional):** For additional security, after deployment you can manually modify the `AWSAFTAdmin` trust policy to replace the `workspace:*` wildcard with explicit workspace names (e.g., `workspace:my-aft-workspace`). Note that this customization must be maintained outside of AFT and re-applied after AFT updates.



## Known Limitations

### Customization Triggers Concurrency

When `aft_customization_triggers` is configured with `["account_move"]`, customization re-executions triggered by account moves bypass the `maximum_concurrent_customizations` throttle. Each account move generates a separate Control Tower event (with the Organizations vending method, an `aft.organizations` event) that invokes the provisioning framework independently. Moving many accounts between OUs simultaneously (e.g., a bulk reorganization) may result in concurrent customization executions exceeding the configured maximum. For environments where bulk account moves are expected, consider staggering the moves or implementing EventBridge-layer throttling.

### Customization Triggers Supported Event Paths

Customization triggers are detected from `UpdateManagedAccount` events only: AWS Control Tower's own events and, with the Organizations vending method, the `aft.organizations` events that AFT publishes. When an account is moved to a different OU through Account Factory, the `account_move` trigger fires. This includes AFT-mediated moves with the Service Catalog vending method, where you change the `ManagedOrganizationalUnit` value in an account request file. With the Organizations vending method, AFT makes that move through AWS Organizations and then publishes an `aft.organizations` `UpdateManagedAccount` event, from which the `account_move` trigger fires.

The following paths do **not** emit an `UpdateManagedAccount` event and therefore do not trigger customization re-execution:

- Moving an account directly in AWS Organizations (outside Account Factory and AFT). This also places the account out of sync with Control Tower governance until it is re-enrolled.
- Enrolling an existing account via Auto Enroll (registering an OU that contains existing accounts). Enrollment is not an account move; accounts onboarded this way receive customizations through the normal AFT account request flow, not through `account_move`.

If an account reaches its target OU through one of these paths, re-run customizations manually via the `aft-invoke-customizations` Step Function.



<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
|------|---------|
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.6.1, < 2.0.0 |
| <a name="requirement_aws"></a> [aws](#requirement\_aws) | >= 6.0.0, < 7.0.0 |

## Providers

| Name | Version |
|------|---------|
| <a name="provider_aws"></a> [aws](#provider\_aws) | >= 6.0.0, < 7.0.0 |
| <a name="provider_local"></a> [local](#provider\_local) | n/a |

## Modules

| Name | Source | Version |
|------|--------|---------|
| <a name="module_aft_account_provisioning_framework"></a> [aft\_account\_provisioning\_framework](#module\_aft\_account\_provisioning\_framework) | ./modules/aft-account-provisioning-framework | n/a |
| <a name="module_aft_account_request_framework"></a> [aft\_account\_request\_framework](#module\_aft\_account\_request\_framework) | ./modules/aft-account-request-framework | n/a |
| <a name="module_aft_backend"></a> [aft\_backend](#module\_aft\_backend) | ./modules/aft-backend | n/a |
| <a name="module_aft_code_repositories"></a> [aft\_code\_repositories](#module\_aft\_code\_repositories) | ./modules/aft-code-repositories | n/a |
| <a name="module_aft_customizations"></a> [aft\_customizations](#module\_aft\_customizations) | ./modules/aft-customizations | n/a |
| <a name="module_aft_feature_options"></a> [aft\_feature\_options](#module\_aft\_feature\_options) | ./modules/aft-feature-options | n/a |
| <a name="module_aft_iam_roles"></a> [aft\_iam\_roles](#module\_aft\_iam\_roles) | ./modules/aft-iam-roles | n/a |
| <a name="module_aft_lambda_layer"></a> [aft\_lambda\_layer](#module\_aft\_lambda\_layer) | ./modules/aft-lambda-layer | n/a |
| <a name="module_aft_ssm_parameters"></a> [aft\_ssm\_parameters](#module\_aft\_ssm\_parameters) | ./modules/aft-ssm-parameters | n/a |
| <a name="module_packaging"></a> [packaging](#module\_packaging) | ./modules/aft-archives | n/a |

## Resources

| Name | Type |
|------|------|
| [aws_partition.current](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/partition) | data source |
| [aws_service.home_region_validation](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/service) | data source |
| [local_file.python_version](https://registry.terraform.io/providers/hashicorp/local/latest/docs/data-sources/file) | data source |
| [local_file.version](https://registry.terraform.io/providers/hashicorp/local/latest/docs/data-sources/file) | data source |

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| <a name="input_account_customizations_repo_branch"></a> [account\_customizations\_repo\_branch](#input\_account\_customizations\_repo\_branch) | Branch to source account customizations repo from | `string` | `"main"` | no |
| <a name="input_account_customizations_repo_name"></a> [account\_customizations\_repo\_name](#input\_account\_customizations\_repo\_name) | Repository name for the account customizations files. For non-CodeCommit repos, name should be in the format of Org/Repo | `string` | `"aft-account-customizations"` | no |
| <a name="input_account_provisioning_customizations_repo_branch"></a> [account\_provisioning\_customizations\_repo\_branch](#input\_account\_provisioning\_customizations\_repo\_branch) | Branch to source account provisioning customization files | `string` | `"main"` | no |
| <a name="input_account_provisioning_customizations_repo_name"></a> [account\_provisioning\_customizations\_repo\_name](#input\_account\_provisioning\_customizations\_repo\_name) | Repository name for the account provisioning customizations files. For non-CodeCommit repos, name should be in the format of Org/Repo | `string` | `"aft-account-provisioning-customizations"` | no |
| <a name="input_account_provisioning_customizations_workspace_name"></a> [account\_provisioning\_customizations\_workspace\_name](#input\_account\_provisioning\_customizations\_workspace\_name) | Workspace name to use for the account provisioning customizations operation in Terraform Cloud or Enterprise. Note: changing this value for an existing deployment creates a new workspace and orphans the old one - it is not an in-place rename. | `string` | `"ct-aft-account-provisioning-customizations"` | no |
| <a name="input_account_request_repo_branch"></a> [account\_request\_repo\_branch](#input\_account\_request\_repo\_branch) | Branch to source account request repo from | `string` | `"main"` | no |
| <a name="input_account_request_repo_name"></a> [account\_request\_repo\_name](#input\_account\_request\_repo\_name) | Repository name for the account request files. For non-CodeCommit repos, name should be in the format of Org/Repo | `string` | `"aft-account-request"` | no |
| <a name="input_account_request_workspace_name"></a> [account\_request\_workspace\_name](#input\_account\_request\_workspace\_name) | Workspace name to use for the account request operation in Terraform Cloud or Enterprise. Note: changing this value for an existing deployment creates a new workspace and orphans the old one - it is not an in-place rename. | `string` | `"ct-aft-account-request"` | no |
| <a name="input_account_vending_method"></a> [account\_vending\_method](#input\_account\_vending\_method) | Method AFT uses to vend accounts. "service\_catalog" provisions and updates accounts through AWS Control Tower Account Factory in AWS Service Catalog; the plan fails if Service Catalog is not available in ct\_home\_region. "organizations" creates accounts with AWS Organizations, moves them into their managed OU and waits for Control Tower auto-enrollment to enroll them, in the aft-organizations-account-provisioning Step Function. It needs a landing zone that is ACTIVE with auto-enrollment on, and managed OUs registered with Control Tower. Written to SSM /aft/config/account-vending-method. | `string` | `"service_catalog"` | no |
| <a name="input_aft_backend_bucket_access_logs_object_expiration_days"></a> [aft\_backend\_bucket\_access\_logs\_object\_expiration\_days](#input\_aft\_backend\_bucket\_access\_logs\_object\_expiration\_days) | Amount of days to keep the objects stored in the access logs bucket for AFT backend buckets | `number` | `365` | no |
| <a name="input_aft_codebuild_compute_type"></a> [aft\_codebuild\_compute\_type](#input\_aft\_codebuild\_compute\_type) | The CodeBuild compute type that build projects will use. | `string` | `"BUILD_GENERAL1_MEDIUM"` | no |
| <a name="input_aft_customer_private_subnets"></a> [aft\_customer\_private\_subnets](#input\_aft\_customer\_private\_subnets) | A list of private subnets to deploy AFT resources in, if customer is providing an existing VPC. Only supported for new deployments. | `list(string)` | `[]` | no |
| <a name="input_aft_customer_vpc_id"></a> [aft\_customer\_vpc\_id](#input\_aft\_customer\_vpc\_id) | The VPC ID to deploy AFT resources in, if customer is providing an existing VPC. Only supported for new deployments. | `string` | `null` | no |
| <a name="input_aft_customization_triggers"></a> [aft\_customization\_triggers](#input\_aft\_customization\_triggers) | List of customization trigger tokens. When non-empty, matching events trigger customization re-execution with provisioning bypass. Valid tokens: account\_move. Per-account opt-out via account\_skip\_customization\_triggers attribute in aft-request. | `list(string)` | `[]` | no |
| <a name="input_aft_enable_vpc"></a> [aft\_enable\_vpc](#input\_aft\_enable\_vpc) | Flag turning use of VPC on/off for AFT | `bool` | `true` | no |
| <a name="input_aft_feature_cloudtrail_data_events"></a> [aft\_feature\_cloudtrail\_data\_events](#input\_aft\_feature\_cloudtrail\_data\_events) | Feature flag toggling CloudTrail data events on/off | `bool` | `false` | no |
| <a name="input_aft_feature_delete_default_vpcs_enabled"></a> [aft\_feature\_delete\_default\_vpcs\_enabled](#input\_aft\_feature\_delete\_default\_vpcs\_enabled) | Feature flag toggling deletion of default VPCs on/off. Acts on the AFT management account only: when the account provisioning framework runs for an account, AFT deletes the AFT management account's default VPCs in the Regions enabled for that account. To delete the default VPCs of accounts created with the organizations vending method, use aft\_feature\_delete\_vended\_account\_default\_vpcs\_enabled. | `bool` | `false` | no |
| <a name="input_aft_feature_delete_vended_account_default_vpcs_enabled"></a> [aft\_feature\_delete\_vended\_account\_default\_vpcs\_enabled](#input\_aft\_feature\_delete\_vended\_account\_default\_vpcs\_enabled) | Organizations vending method only. When true, right after a new account is created and moved to its OU, before AFT waits for Control Tower to enroll it, a Step Function step deletes its default VPC in every Region the landing zone governs. Control Tower enables governed opt-in Regions for the account during enrollment: the step waits for them, up to 30 minutes after the Step Function execution started, and deletes their default VPCs once they are enabled. Regions it could not finish are named in a warning on the AFT notifications topic. Applies to newly created accounts only, not to updates of existing accounts. Independent of aft\_feature\_delete\_default\_vpcs\_enabled, which covers the AFT management account. Written to SSM /aft/config/feature/delete-vended-account-default-vpcs-enabled. | `bool` | `false` | no |
| <a name="input_aft_feature_enterprise_support"></a> [aft\_feature\_enterprise\_support](#input\_aft\_feature\_enterprise\_support) | Feature flag toggling Enterprise Support enrollment on/off | `bool` | `false` | no |
| <a name="input_aft_feature_governance_validation"></a> [aft\_feature\_governance\_validation](#input\_aft\_feature\_governance\_validation) | Organizations vending method only. When true, after the account is enrolled, a Step Function step compares the baselines and controls enabled on its OU with what the account inherited. Written to SSM /aft/config/feature/governance-validation-enabled. | `bool` | `true` | no |
| <a name="input_aft_framework_repo_git_ref"></a> [aft\_framework\_repo\_git\_ref](#input\_aft\_framework\_repo\_git\_ref) | Git branch from which the AFT framework should be sourced from | `string` | `null` | no |
| <a name="input_aft_framework_repo_url"></a> [aft\_framework\_repo\_url](#input\_aft\_framework\_repo\_url) | Git repo URL where the AFT framework should be sourced from | `string` | `"https://github.com/aws-ia/terraform-aws-control_tower_account_factory.git"` | no |
| <a name="input_aft_management_account_id"></a> [aft\_management\_account\_id](#input\_aft\_management\_account\_id) | AFT Management Account ID | `string` | n/a | yes |
| <a name="input_aft_metrics_reporting"></a> [aft\_metrics\_reporting](#input\_aft\_metrics\_reporting) | Flag toggling reporting of operational metrics | `bool` | `true` | no |
| <a name="input_aft_organizations_provisioning_timeout_seconds"></a> [aft\_organizations\_provisioning\_timeout\_seconds](#input\_aft\_organizations\_provisioning\_timeout\_seconds) | Organizations vending method only. TimeoutSeconds of the aft-organizations-account-provisioning Step Function: how long one account request may take, including the wait for Control Tower to enroll the account and apply its OU's controls. Raise it for organizations with many concurrent account moves, or OUs with many controls. Must be between 5400 and 86400. | `number` | `7200` | no |
| <a name="input_aft_plan_output_export_enabled"></a> [aft\_plan\_output\_export\_enabled](#input\_aft\_plan\_output\_export\_enabled) | When true, plan-only runs on the HCP Terraform path export plan JSON output to the S3 plan output bucket. When false (default), plan output is only available in the HCP Terraform UI. | `bool` | `false` | no |
| <a name="input_aft_plan_output_retention_days"></a> [aft\_plan\_output\_retention\_days](#input\_aft\_plan\_output\_retention\_days) | Number of days to retain plan output files in the plan output S3 bucket before automatic expiration | `number` | `30` | no |
| <a name="input_aft_vended_account_network"></a> [aft\_vended\_account\_network](#input\_aft\_vended\_account\_network) | Organizations vending method only. VPC that AFT creates in each account it creates, with the same options as the Control Tower Account Factory network settings, which AFT does not read. regions: Regions to create it in, all governed Regions when empty; each must be governed by the landing zone, which AFT checks before it creates the account. cidr: IPv4 VPC CIDR from /16 to /24 inside 10.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16 or 100.64.0.0/10, the same in every account and Region. availability\_zones: 2 or 3 (AFT uses 2 in us-west-1 and eusc-de-east-1). private\_subnets\_per\_az: 0 to 2. public\_subnets: adds a public subnet per AZ with an internet gateway and NAT gateways. AFT creates the VPC as AWSControlTowerExecution, which the Control Tower control that disallows VPC internet access exempts, as it does for Account Factory; VPC block public access still applies. Only new accounts get the VPC; a failed VPC stack fails the account request. Null turns it off. Written to SSM /aft/config/vended-account-network. | <pre>object({<br>    regions                = optional(list(string), [])<br>    cidr                   = optional(string, "172.31.0.0/16")<br>    availability_zones     = optional(number, 3)<br>    private_subnets_per_az = optional(number, 1)<br>    public_subnets         = optional(bool, false)<br>  })</pre> | `null` | no |
| <a name="input_aft_vpc_cidr"></a> [aft\_vpc\_cidr](#input\_aft\_vpc\_cidr) | CIDR Block to allocate to the AFT VPC | `string` | `"192.168.0.0/22"` | no |
| <a name="input_aft_vpc_endpoints"></a> [aft\_vpc\_endpoints](#input\_aft\_vpc\_endpoints) | Flag turning VPC endpoints on/off for AFT VPC | `bool` | `true` | no |
| <a name="input_aft_vpc_private_subnet_01_cidr"></a> [aft\_vpc\_private\_subnet\_01\_cidr](#input\_aft\_vpc\_private\_subnet\_01\_cidr) | CIDR Block to allocate to the Private Subnet 01 | `string` | `"192.168.0.0/24"` | no |
| <a name="input_aft_vpc_private_subnet_02_cidr"></a> [aft\_vpc\_private\_subnet\_02\_cidr](#input\_aft\_vpc\_private\_subnet\_02\_cidr) | CIDR Block to allocate to the Private Subnet 02 | `string` | `"192.168.1.0/24"` | no |
| <a name="input_aft_vpc_public_subnet_01_cidr"></a> [aft\_vpc\_public\_subnet\_01\_cidr](#input\_aft\_vpc\_public\_subnet\_01\_cidr) | CIDR Block to allocate to the Public Subnet 01 | `string` | `"192.168.2.0/25"` | no |
| <a name="input_aft_vpc_public_subnet_02_cidr"></a> [aft\_vpc\_public\_subnet\_02\_cidr](#input\_aft\_vpc\_public\_subnet\_02\_cidr) | CIDR Block to allocate to the Public Subnet 02 | `string` | `"192.168.2.128/25"` | no |
| <a name="input_audit_account_id"></a> [audit\_account\_id](#input\_audit\_account\_id) | Audit Account Id | `string` | n/a | yes |
| <a name="input_backup_recovery_point_retention"></a> [backup\_recovery\_point\_retention](#input\_backup\_recovery\_point\_retention) | Number of days to keep backup recovery points in AFT DynamoDB tables. Default = Never Expire | `number` | `null` | no |
| <a name="input_backup_schedule"></a> [backup\_schedule](#input\_backup\_schedule) | Cron expression for the DynamoDB backup schedule. Default = hourly | `string` | `"cron(0 * * * ? *)"` | no |
| <a name="input_cloudwatch_log_group_enable_cmk_encryption"></a> [cloudwatch\_log\_group\_enable\_cmk\_encryption](#input\_cloudwatch\_log\_group\_enable\_cmk\_encryption) | Flag toggling CloudWatch Log Groups encryption by using the AFT customer managed key stored in KMS. Additional charges apply. Otherwise, logs will use CloudWatch managed server-side encryption. | `bool` | `false` | no |
| <a name="input_cloudwatch_log_group_retention"></a> [cloudwatch\_log\_group\_retention](#input\_cloudwatch\_log\_group\_retention) | Amount of days to keep CloudWatch Log Groups for Lambda functions. 0 = Never Expire | `string` | `"0"` | no |
| <a name="input_concurrent_account_factory_actions"></a> [concurrent\_account\_factory\_actions](#input\_concurrent\_account\_factory\_actions) | Maximum number of accounts that can be provisioned in parallel. The account request processor runs every 5 minutes, starts at most one account request per run, and starts none while the limit is reached. With service\_catalog, the limit applies to the Control Tower enabled baselines (AWSControlTowerBaseline) in UNDER\_CHANGE status. With organizations, it applies to the running executions of the aft-organizations-account-provisioning Step Function. | `number` | `5` | no |
| <a name="input_ct_home_region"></a> [ct\_home\_region](#input\_ct\_home\_region) | The region from which this module will be executed. This MUST be the same region as Control Tower is deployed. | `string` | n/a | yes |
| <a name="input_ct_management_account_id"></a> [ct\_management\_account\_id](#input\_ct\_management\_account\_id) | Control Tower Management Account Id | `string` | n/a | yes |
| <a name="input_github_enterprise_url"></a> [github\_enterprise\_url](#input\_github\_enterprise\_url) | GitHub enterprise URL, if GitHub Enterprise is being used | `string` | `"null"` | no |
| <a name="input_gitlab_selfmanaged_url"></a> [gitlab\_selfmanaged\_url](#input\_gitlab\_selfmanaged\_url) | GitLab SelfManaged URL, if GitLab SelfManaged is being used | `string` | `"null"` | no |
| <a name="input_global_codebuild_timeout"></a> [global\_codebuild\_timeout](#input\_global\_codebuild\_timeout) | Codebuild build timeout | `number` | `60` | no |
| <a name="input_global_customizations_repo_branch"></a> [global\_customizations\_repo\_branch](#input\_global\_customizations\_repo\_branch) | Branch to source global customizations repo from | `string` | `"main"` | no |
| <a name="input_global_customizations_repo_name"></a> [global\_customizations\_repo\_name](#input\_global\_customizations\_repo\_name) | Repository name for the global customization files. For non-CodeCommit repos, name should be in the format of Org/Repo | `string` | `"aft-global-customizations"` | no |
| <a name="input_governance_validation_mode"></a> [governance\_validation\_mode](#input\_governance\_validation\_mode) | Organizations vending method only. What happens when governance validation finds a gap: "warn" logs it, publishes it to the AFT notifications topic and provisioning continues, "fail" fails the account request. Written to SSM /aft/config/governance-validation-mode. | `string` | `"warn"` | no |
| <a name="input_log_archive_account_id"></a> [log\_archive\_account\_id](#input\_log\_archive\_account\_id) | Log Archive Account Id | `string` | n/a | yes |
| <a name="input_log_archive_bucket_object_expiration_days"></a> [log\_archive\_bucket\_object\_expiration\_days](#input\_log\_archive\_bucket\_object\_expiration\_days) | Amount of days to keep the objects stored in the AFT logging bucket | `number` | `365` | no |
| <a name="input_maximum_concurrent_customizations"></a> [maximum\_concurrent\_customizations](#input\_maximum\_concurrent\_customizations) | Maximum number of customizations/pipelines to run at once | `number` | `5` | no |
| <a name="input_sfn_s3_bucket_object_expiration_days"></a> [sfn\_s3\_bucket\_object\_expiration\_days](#input\_sfn\_s3\_bucket\_object\_expiration\_days) | Amount of days to keep the objects stored in the CodePipeline bucket for AFT Step Functions | `number` | `90` | no |
| <a name="input_sns_topic_enable_cmk_encryption"></a> [sns\_topic\_enable\_cmk\_encryption](#input\_sns\_topic\_enable\_cmk\_encryption) | Flag toggling SNS topics encryption by using the AFT Customer managed key stored in KMS. Additional charges apply. Otherwise the SNS topics are encrypted using the AWS-managed KMS key. | `bool` | `false` | no |
| <a name="input_tags"></a> [tags](#input\_tags) | Map of tags to apply to resources deployed by AFT. | `map(any)` | `null` | no |
| <a name="input_terraform_api_endpoint"></a> [terraform\_api\_endpoint](#input\_terraform\_api\_endpoint) | API Endpoint for Terraform. Must be in the format of https://xxx.xxx. | `string` | `"https://app.terraform.io/api/v2/"` | no |
| <a name="input_terraform_checksum"></a> [terraform\_checksum](#input\_terraform\_checksum) | Expected hex digest of `terraform_<terraform_version>_linux_amd64.zip` for terraform\_checksum\_algorithm. For sha256, use the value from HashiCorp's `terraform_<terraform_version>_SHA256SUMS` file. Set together with terraform\_checksum\_algorithm | `string` | `""` | no |
| <a name="input_terraform_checksum_algorithm"></a> [terraform\_checksum\_algorithm](#input\_terraform\_checksum\_algorithm) | Hash algorithm used to verify the Terraform CLI zip that AFT CodeBuild projects download - valid values are sha256 or sha512. Set together with terraform\_checksum; leave both empty to skip the check | `string` | `""` | no |
| <a name="input_terraform_create_pipeline_lock_file"></a> [terraform\_create\_pipeline\_lock\_file](#input\_terraform\_create\_pipeline\_lock\_file) | Content of the `.terraform.lock.hcl` for the aft-create-pipeline CodeBuild project, for example `file("aft-create-pipeline.terraform.lock.hcl")`; independent of terraform\_lockfile\_enforcement. When set, that project checks the stored file against its SHA-256 and runs `terraform init -lockfile=readonly`, with every terraform\_distribution; when empty, it resolves providers from the registry. To create it, copy `aft-providers.jinja` to a temporary `.tf` file in `sources/aft-customizations-common/templates/customizations_pipeline` at the AFT version you deploy (aft\_framework\_repo\_git\_ref), then run `terraform init -backend=false` and `terraform providers lock -platform=linux_amd64` (always include `linux_amd64`). Regenerate it when an AFT upgrade changes that template's provider constraints. The stored S3 object gets AFT's tags, so tags can have at most 9 entries when this is set | `string` | `""` | no |
| <a name="input_terraform_distribution"></a> [terraform\_distribution](#input\_terraform\_distribution) | Terraform distribution being used for AFT - valid values are oss, tfc, or tfe | `string` | `"oss"` | no |
| <a name="input_terraform_lockfile_enforcement"></a> [terraform\_lockfile\_enforcement](#input\_terraform\_lockfile\_enforcement) | Fail the account request, account provisioning customizations, global customizations and account customizations builds when a Terraform directory (`terraform`, or `<customization>/terraform` in account customizations) has no committed `.terraform.lock.hcl`, and run `terraform init -lockfile=readonly` (with tfc or tfe, AFT only checks that the file exists and uploads it). Repositories created from AFT templates before this input list `.terraform.lock.hcl` in `.gitignore`: remove that line and commit the lock files before turning this on. To create a lock file, copy `aft-providers.jinja` to a temporary `.tf` file, then run `terraform init -backend=false` and `terraform providers lock -platform=linux_amd64`, adding `-platform` for other platforms you use; without `linux_amd64` checksums the build fails. It guards against provider changes from the registry, not against commits to these repositories or principals that can start or update the AFT CodeBuild projects. aft-create-pipeline is covered by terraform\_create\_pipeline\_lock\_file | `bool` | `false` | no |
| <a name="input_terraform_oidc_aws_audience"></a> [terraform\_oidc\_aws\_audience](#input\_terraform\_oidc\_aws\_audience) | The audience value to use in run identity tokens for HCP dynamic credentials (OIDC). var.aft\_feature\_hcp\_oidc must be set to true to enable OIDC. | `string` | `"aws.workload.identity"` | no |
| <a name="input_terraform_oidc_hostname"></a> [terraform\_oidc\_hostname](#input\_terraform\_oidc\_hostname) | The hostname of the TFC or TFE instance to use with AWS when configuring dynamic credentials (OIDC). var.aft\_feature\_hcp\_oidc must be set to true to enable OIDC. | `string` | `"app.terraform.io"` | no |
| <a name="input_terraform_oidc_integration"></a> [terraform\_oidc\_integration](#input\_terraform\_oidc\_integration) | Enable HCP Terraform’s native OpenID Connect integration with AWS to get dynamic credentials for the AWS provider in your HCP Terraform runs | `bool` | `false` | no |
| <a name="input_terraform_org_name"></a> [terraform\_org\_name](#input\_terraform\_org\_name) | Organization name for Terraform Cloud or Enterprise | `string` | `"null"` | no |
| <a name="input_terraform_project_name"></a> [terraform\_project\_name](#input\_terraform\_project\_name) | Project name for Terraform Cloud or Enterprise - project must exist before deployment | `string` | `"Default Project"` | no |
| <a name="input_terraform_token"></a> [terraform\_token](#input\_terraform\_token) | Terraform token for Cloud or Enterprise | `string` | `"null"` | no |
| <a name="input_terraform_version"></a> [terraform\_version](#input\_terraform\_version) | Terraform version being used for AFT | `string` | `"1.6.1"` | no |
| <a name="input_tf_backend_secondary_region"></a> [tf\_backend\_secondary\_region](#input\_tf\_backend\_secondary\_region) | AFT creates a backend for state tracking for its own state as well as OSS cases. The backend's primary region is the same as the AFT region, but this defines the secondary region to replicate to. | `string` | `""` | no |
| <a name="input_vcs_provider"></a> [vcs\_provider](#input\_vcs\_provider) | Customer VCS Provider - valid inputs are codecommit, bitbucket, github, githubenterprise, gitlab, or gitLab self-managed | `string` | `"codecommit"` | no |

## Outputs

| Name | Description |
|------|-------------|
| <a name="output_account_customizations_repo_branch"></a> [account\_customizations\_repo\_branch](#output\_account\_customizations\_repo\_branch) | n/a |
| <a name="output_account_customizations_repo_name"></a> [account\_customizations\_repo\_name](#output\_account\_customizations\_repo\_name) | n/a |
| <a name="output_account_provisioning_customizations_repo_branch"></a> [account\_provisioning\_customizations\_repo\_branch](#output\_account\_provisioning\_customizations\_repo\_branch) | n/a |
| <a name="output_account_provisioning_customizations_repo_name"></a> [account\_provisioning\_customizations\_repo\_name](#output\_account\_provisioning\_customizations\_repo\_name) | n/a |
| <a name="output_account_request_repo_branch"></a> [account\_request\_repo\_branch](#output\_account\_request\_repo\_branch) | n/a |
| <a name="output_account_request_repo_name"></a> [account\_request\_repo\_name](#output\_account\_request\_repo\_name) | n/a |
| <a name="output_aft_access_logs_primary_backend_bucket_id"></a> [aft\_access\_logs\_primary\_backend\_bucket\_id](#output\_aft\_access\_logs\_primary\_backend\_bucket\_id) | n/a |
| <a name="output_aft_account_provisioning_framework_step_function_arn"></a> [aft\_account\_provisioning\_framework\_step\_function\_arn](#output\_aft\_account\_provisioning\_framework\_step\_function\_arn) | n/a |
| <a name="output_aft_admin_role_arn"></a> [aft\_admin\_role\_arn](#output\_aft\_admin\_role\_arn) | n/a |
| <a name="output_aft_audit_exec_role_arn"></a> [aft\_audit\_exec\_role\_arn](#output\_aft\_audit\_exec\_role\_arn) | n/a |
| <a name="output_aft_backend_lock_table_name"></a> [aft\_backend\_lock\_table\_name](#output\_aft\_backend\_lock\_table\_name) | n/a |
| <a name="output_aft_backend_primary_kms_key_alias_arn"></a> [aft\_backend\_primary\_kms\_key\_alias\_arn](#output\_aft\_backend\_primary\_kms\_key\_alias\_arn) | n/a |
| <a name="output_aft_backend_primary_kms_key_id"></a> [aft\_backend\_primary\_kms\_key\_id](#output\_aft\_backend\_primary\_kms\_key\_id) | n/a |
| <a name="output_aft_backend_secondary_kms_key_alias_arn"></a> [aft\_backend\_secondary\_kms\_key\_alias\_arn](#output\_aft\_backend\_secondary\_kms\_key\_alias\_arn) | n/a |
| <a name="output_aft_backend_secondary_kms_key_id"></a> [aft\_backend\_secondary\_kms\_key\_id](#output\_aft\_backend\_secondary\_kms\_key\_id) | n/a |
| <a name="output_aft_controltower_events_table_name"></a> [aft\_controltower\_events\_table\_name](#output\_aft\_controltower\_events\_table\_name) | n/a |
| <a name="output_aft_ct_management_exec_role_arn"></a> [aft\_ct\_management\_exec\_role\_arn](#output\_aft\_ct\_management\_exec\_role\_arn) | n/a |
| <a name="output_aft_customization_triggers"></a> [aft\_customization\_triggers](#output\_aft\_customization\_triggers) | n/a |
| <a name="output_aft_exec_role_arn"></a> [aft\_exec\_role\_arn](#output\_aft\_exec\_role\_arn) | n/a |
| <a name="output_aft_failure_sns_topic_arn"></a> [aft\_failure\_sns\_topic\_arn](#output\_aft\_failure\_sns\_topic\_arn) | n/a |
| <a name="output_aft_feature_cloudtrail_data_events"></a> [aft\_feature\_cloudtrail\_data\_events](#output\_aft\_feature\_cloudtrail\_data\_events) | n/a |
| <a name="output_aft_feature_delete_default_vpcs_enabled"></a> [aft\_feature\_delete\_default\_vpcs\_enabled](#output\_aft\_feature\_delete\_default\_vpcs\_enabled) | n/a |
| <a name="output_aft_feature_enterprise_support"></a> [aft\_feature\_enterprise\_support](#output\_aft\_feature\_enterprise\_support) | n/a |
| <a name="output_aft_features_step_function_arn"></a> [aft\_features\_step\_function\_arn](#output\_aft\_features\_step\_function\_arn) | n/a |
| <a name="output_aft_invoke_customizations_step_function_arn"></a> [aft\_invoke\_customizations\_step\_function\_arn](#output\_aft\_invoke\_customizations\_step\_function\_arn) | n/a |
| <a name="output_aft_kms_key_alias_arn"></a> [aft\_kms\_key\_alias\_arn](#output\_aft\_kms\_key\_alias\_arn) | n/a |
| <a name="output_aft_kms_key_id"></a> [aft\_kms\_key\_id](#output\_aft\_kms\_key\_id) | n/a |
| <a name="output_aft_log_archive_exec_role_arn"></a> [aft\_log\_archive\_exec\_role\_arn](#output\_aft\_log\_archive\_exec\_role\_arn) | n/a |
| <a name="output_aft_management_account_id"></a> [aft\_management\_account\_id](#output\_aft\_management\_account\_id) | n/a |
| <a name="output_aft_primary_backend_bucket_id"></a> [aft\_primary\_backend\_bucket\_id](#output\_aft\_primary\_backend\_bucket\_id) | n/a |
| <a name="output_aft_request_audit_table_name"></a> [aft\_request\_audit\_table\_name](#output\_aft\_request\_audit\_table\_name) | n/a |
| <a name="output_aft_request_metadata_table_name"></a> [aft\_request\_metadata\_table\_name](#output\_aft\_request\_metadata\_table\_name) | n/a |
| <a name="output_aft_request_table_name"></a> [aft\_request\_table\_name](#output\_aft\_request\_table\_name) | n/a |
| <a name="output_aft_secondary_backend_bucket_id"></a> [aft\_secondary\_backend\_bucket\_id](#output\_aft\_secondary\_backend\_bucket\_id) | n/a |
| <a name="output_aft_sns_topic_arn"></a> [aft\_sns\_topic\_arn](#output\_aft\_sns\_topic\_arn) | n/a |
| <a name="output_aft_vpc_cidr"></a> [aft\_vpc\_cidr](#output\_aft\_vpc\_cidr) | n/a |
| <a name="output_aft_vpc_private_subnet_01_cidr"></a> [aft\_vpc\_private\_subnet\_01\_cidr](#output\_aft\_vpc\_private\_subnet\_01\_cidr) | n/a |
| <a name="output_aft_vpc_private_subnet_02_cidr"></a> [aft\_vpc\_private\_subnet\_02\_cidr](#output\_aft\_vpc\_private\_subnet\_02\_cidr) | n/a |
| <a name="output_aft_vpc_public_subnet_01_cidr"></a> [aft\_vpc\_public\_subnet\_01\_cidr](#output\_aft\_vpc\_public\_subnet\_01\_cidr) | n/a |
| <a name="output_aft_vpc_public_subnet_02_cidr"></a> [aft\_vpc\_public\_subnet\_02\_cidr](#output\_aft\_vpc\_public\_subnet\_02\_cidr) | n/a |
| <a name="output_audit_account_id"></a> [audit\_account\_id](#output\_audit\_account\_id) | n/a |
| <a name="output_backup_recovery_point_retention"></a> [backup\_recovery\_point\_retention](#output\_backup\_recovery\_point\_retention) | n/a |
| <a name="output_cloudwatch_log_group_retention"></a> [cloudwatch\_log\_group\_retention](#output\_cloudwatch\_log\_group\_retention) | n/a |
| <a name="output_ct_home_region"></a> [ct\_home\_region](#output\_ct\_home\_region) | n/a |
| <a name="output_ct_management_account_id"></a> [ct\_management\_account\_id](#output\_ct\_management\_account\_id) | n/a |
| <a name="output_github_enterprise_url"></a> [github\_enterprise\_url](#output\_github\_enterprise\_url) | n/a |
| <a name="output_gitlab_selfmanaged_url"></a> [gitlab\_selfmanaged\_url](#output\_gitlab\_selfmanaged\_url) | n/a |
| <a name="output_global_customizations_repo_branch"></a> [global\_customizations\_repo\_branch](#output\_global\_customizations\_repo\_branch) | n/a |
| <a name="output_global_customizations_repo_name"></a> [global\_customizations\_repo\_name](#output\_global\_customizations\_repo\_name) | n/a |
| <a name="output_log_archive_account_id"></a> [log\_archive\_account\_id](#output\_log\_archive\_account\_id) | n/a |
| <a name="output_maximum_concurrent_customizations"></a> [maximum\_concurrent\_customizations](#output\_maximum\_concurrent\_customizations) | n/a |
| <a name="output_terraform_api_endpoint"></a> [terraform\_api\_endpoint](#output\_terraform\_api\_endpoint) | n/a |
| <a name="output_terraform_distribution"></a> [terraform\_distribution](#output\_terraform\_distribution) | n/a |
| <a name="output_terraform_org_name"></a> [terraform\_org\_name](#output\_terraform\_org\_name) | n/a |
| <a name="output_terraform_version"></a> [terraform\_version](#output\_terraform\_version) | n/a |
| <a name="output_tf_backend_secondary_region"></a> [tf\_backend\_secondary\_region](#output\_tf\_backend\_secondary\_region) | n/a |
| <a name="output_vcs_provider"></a> [vcs\_provider](#output\_vcs\_provider) | n/a |
<!-- END_TF_DOCS -->
