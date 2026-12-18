# Copyright Amazon.com, Inc. or its affiliates. All rights reserved.
# SPDX-License-Identifier: Apache-2.0
#
"""Create the VPC of a new account vended by the organizations method."""

import ipaddress
import json
import logging
from dataclasses import dataclass
from typing import TYPE_CHECKING, Any, Dict, List, Optional, Sequence

from aft_common.aft_utils import sanitize_input_for_logging
from boto3.session import Session
from botocore.exceptions import ClientError

if TYPE_CHECKING:
    from mypy_boto3_cloudformation import CloudFormationClient
    from mypy_boto3_ec2 import EC2Client
    from mypy_boto3_iam import IAMClient
else:
    CloudFormationClient = object
    EC2Client = object
    IAMClient = object

logger = logging.getLogger("aft")

NETWORK_STACK_NAME = "aft-vended-account-vpc"
# The names of the VPC that Control Tower Account Factory creates
# (aws-controltower-VPC) and of the flow logs role that the OU Region deny
# control (CT.MULTISERVICE.PV.1) exempts.
MANAGED_RESOURCE_PREFIX = "aws-controltower"
FLOW_LOGS_ROLE_NAME = "AWSControlTower_VPCFlowLogsRole"
FLOW_LOGS_ROLE_POLICY = "service-role/AWSLambdaBasicExecutionRole"
LOGS_RETENTION_IN_DAYS = "90"

# AFT uses 2 Availability Zones in these Regions.
TWO_AZ_REGIONS = frozenset({"us-west-1", "eusc-de-east-1"})
# The Availability Zones AFT uses in these Regions. In other Regions it uses
# every Availability Zone of the account, sorted by name.
FIXED_REGION_AZS = {
    "us-east-1": ["us-east-1a", "us-east-1b", "us-east-1c"],
    "us-east-2": ["us-east-2a", "us-east-2b", "us-east-2c"],
    "us-west-2": ["us-west-2a", "us-west-2b", "us-west-2c"],
    "ca-central-1": ["ca-central-1a", "ca-central-1b", "ca-central-1d"],
    "sa-east-1": ["sa-east-1a", "sa-east-1b", "sa-east-1c"],
    "eu-west-1": ["eu-west-1a", "eu-west-1b", "eu-west-1c"],
    "eu-west-2": ["eu-west-2a", "eu-west-2b", "eu-west-2c"],
    "eu-west-3": ["eu-west-3a", "eu-west-3b", "eu-west-3c"],
    "eu-north-1": ["eu-north-1a", "eu-north-1b", "eu-north-1c"],
    "eu-central-1": ["eu-central-1a", "eu-central-1b", "eu-central-1c"],
    "ap-northeast-1": ["ap-northeast-1a", "ap-northeast-1c", "ap-northeast-1d"],
    "ap-northeast-2": ["ap-northeast-2a", "ap-northeast-2b", "ap-northeast-2c"],
    "ap-south-1": ["ap-south-1a", "ap-south-1b", "ap-south-1c"],
    "ap-southeast-1": ["ap-southeast-1a", "ap-southeast-1b", "ap-southeast-1c"],
    "ap-southeast-2": ["ap-southeast-2a", "ap-southeast-2b", "ap-southeast-2c"],
}

# AFT splits the VPC CIDR into 9 equal blocks (4 more mask bits) and assigns
# them, sorted as text, to the subnet parameters in this order. Subnets that
# are not created get "None".
SUBNET_BLOCKS = 9
SUBNET_PARAMETER_ORDER = (
    "PublicSubnet3CIDR",
    "PublicSubnet2CIDR",
    "PrivateSubnet3BCIDR",
    "PrivateSubnet2BCIDR",
    "PrivateSubnet2ACIDR",
    "PrivateSubnet1BCIDR",
    "PrivateSubnet1ACIDR",
    "PrivateSubnet3ACIDR",
    "PublicSubnet1CIDR",
)
UNUSED_SUBNET = "None"
# The template's 4th Availability Zone, which AFT doesn't use.
FOURTH_AZ_PARAMETERS = (
    "PublicSubnet4CIDR",
    "PrivateSubnet4ACIDR",
    "PrivateSubnet4BCIDR",
)

# AFT accepts only VPC CIDRs inside these ranges.
ALLOWED_CIDR_RANGES = tuple(
    ipaddress.IPv4Network(cidr)
    for cidr in ("10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16", "100.64.0.0/10")
)

_FAILED_STATUSES = frozenset(
    {"CREATE_FAILED", "ROLLBACK_IN_PROGRESS", "ROLLBACK_FAILED", "ROLLBACK_COMPLETE"}
)


class NetworkConfigurationError(Exception):
    """The account's VPC could not be created. Retrying the step does not help."""


@dataclass(frozen=True)
class NetworkConfig:
    regions: List[str]
    cidr: str
    availability_zones: int
    private_subnets_per_az: int
    public_subnets: bool


def parse_network_config(raw: str) -> Optional[NetworkConfig]:
    """The configuration Terraform writes to SSM as JSON, or None when the
    feature is turned off ("null")."""
    data = json.loads(raw)
    if data is None:
        return None
    return NetworkConfig(
        regions=list(data.get("regions") or []),
        cidr=str(data["cidr"]),
        availability_zones=int(data["availability_zones"]),
        private_subnets_per_az=int(data["private_subnets_per_az"]),
        public_subnets=bool(data["public_subnets"]),
    )


def check_vpc_cidr(cidr: str) -> None:
    """:raises NetworkConfigurationError: unless ``cidr`` is an IPv4 network
    address from /16 to /24 inside ALLOWED_CIDR_RANGES."""
    try:
        network = ipaddress.ip_network(cidr)
    except ValueError as error:
        raise NetworkConfigurationError(
            f"The VPC CIDR {cidr} is not an IPv4 network address: {error}"
        ) from error
    if (
        not isinstance(network, ipaddress.IPv4Network)
        or not 16 <= network.prefixlen <= 24
    ):
        raise NetworkConfigurationError(
            f"The VPC CIDR {cidr} must be an IPv4 block from /16 to /24"
        )
    if not any(network.subnet_of(allowed) for allowed in ALLOWED_CIDR_RANGES):
        raise NetworkConfigurationError(
            f"The VPC CIDR {cidr} must be inside 10.0.0.0/8, 172.16.0.0/12, "
            "192.168.0.0/16 or 100.64.0.0/10"
        )


def network_regions(
    config: NetworkConfig, governed_regions: Sequence[str]
) -> List[str]:
    """The Regions to create the VPC in: the configured ones, or every
    governed Region when none are configured.

    :raises NetworkConfigurationError: for a configured Region the landing
        zone doesn't govern.
    """
    if not config.regions:
        return sorted(governed_regions)
    ungoverned = sorted(set(config.regions) - set(governed_regions))
    if ungoverned:
        raise NetworkConfigurationError(
            f"The VPC Regions {ungoverned} are not governed by the landing zone"
        )
    return sorted(set(config.regions))


def check_network_config(
    config: NetworkConfig, governed_regions: Sequence[str]
) -> List[str]:
    """Check the CIDR and the Regions and return the Regions to create the
    VPC in.

    :raises NetworkConfigurationError: for a CIDR outside ALLOWED_CIDR_RANGES
        or a Region the landing zone doesn't govern.
    """
    check_vpc_cidr(config.cidr)
    return network_regions(config, governed_regions)


def az_count(config: NetworkConfig, region: str) -> int:
    if region in TWO_AZ_REGIONS:
        return 2
    return config.availability_zones


def availability_zones(ec2_client: EC2Client, region: str, count: int) -> List[str]:
    """The template's AvailabilityZones parameter: FIXED_REGION_AZS, otherwise
    every Availability Zone of the account, sorted by name. The template uses
    the first ``count``."""
    zones = FIXED_REGION_AZS.get(region)
    if zones is None:
        zones = sorted(
            zone["ZoneName"]
            for zone in ec2_client.describe_availability_zones(
                Filters=[{"Name": "zone-type", "Values": ["availability-zone"]}]
            )["AvailabilityZones"]
        )
    if len(zones) < count:
        raise NetworkConfigurationError(
            f"{region} has {len(zones)} Availability Zones, {count} needed"
        )
    return list(zones)


def subnet_cidrs(config: NetworkConfig, azs: int) -> Dict[str, str]:
    """The template's subnet CIDR parameters (see SUBNET_PARAMETER_ORDER)."""
    network = ipaddress.ip_network(config.cidr)
    blocks = sorted(
        str(block) for block in list(network.subnets(prefixlen_diff=4))[:SUBNET_BLOCKS]
    )
    used = set()
    if config.public_subnets:
        used |= {f"PublicSubnet{slot}CIDR" for slot in range(1, azs + 1)}
    for suffix, needed in (("A", 1), ("B", 2)):
        if config.private_subnets_per_az >= needed:
            used |= {f"PrivateSubnet{slot}{suffix}CIDR" for slot in range(1, azs + 1)}
    params = {
        name: block if name in used else UNUSED_SUBNET
        for name, block in zip(SUBNET_PARAMETER_ORDER, blocks)
    }
    params.update({name: "" for name in FOURTH_AZ_PARAMETERS})
    return params


def stack_parameters(
    config: NetworkConfig, region_azs: List[str], azs: int, flow_logs_role_arn: str
) -> List[Dict[str, str]]:
    values = {
        "VPCCIDR": config.cidr,
        "NumberOfAZs": str(azs),
        "AvailabilityZones": ",".join(region_azs),
        "CreatePublicSubnets": str(config.public_subnets).lower(),
        "CreatePrivateSubnets": str(config.private_subnets_per_az >= 1).lower(),
        "CreateAdditionalPrivateSubnets": str(
            config.private_subnets_per_az >= 2
        ).lower(),
        "ManagedResourcePrefix": MANAGED_RESOURCE_PREFIX,
        "LogsRetentionInDays": LOGS_RETENTION_IN_DAYS,
        "CreateVPCFlowLogsRole": "false",
        "VPCFlowLogsRoleArn": flow_logs_role_arn,
        **subnet_cidrs(config, azs),
    }
    return [{"ParameterKey": k, "ParameterValue": v} for k, v in sorted(values.items())]


def flow_logs_role_trust_policy(account_id: str) -> str:
    """Trust policy of the flow logs role: VPC Flow Logs, only on behalf of
    this account (aws:SourceAccount), as the VPC Flow Logs IAM role
    documentation recommends."""
    return json.dumps(
        {
            "Version": "2012-10-17",
            "Statement": [
                {
                    "Effect": "Allow",
                    "Principal": {"Service": "vpc-flow-logs.amazonaws.com"},
                    "Action": "sts:AssumeRole",
                    "Condition": {"StringEquals": {"aws:SourceAccount": account_id}},
                }
            ],
        }
    )


def ensure_flow_logs_role(
    iam_client: IAMClient, partition: str, account_id: str
) -> str:
    """Create the VPC flow logs role once, outside the stacks, so deleting one
    Region's stack doesn't break the other Regions' flow logs. Returns its
    ARN; reuses the role when it exists."""
    try:
        role = iam_client.get_role(RoleName=FLOW_LOGS_ROLE_NAME)["Role"]
    except ClientError as error:
        if error.response.get("Error", {}).get("Code") != "NoSuchEntity":
            raise
        role = iam_client.create_role(
            RoleName=FLOW_LOGS_ROLE_NAME,
            AssumeRolePolicyDocument=flow_logs_role_trust_policy(account_id),
            Path="/",
        )["Role"]
        logger.info(f"Created {FLOW_LOGS_ROLE_NAME}")
    iam_client.attach_role_policy(
        RoleName=FLOW_LOGS_ROLE_NAME,
        PolicyArn=f"arn:{partition}:iam::aws:policy/{FLOW_LOGS_ROLE_POLICY}",
    )
    return str(role["Arn"])


def _describe_stack(cfn: CloudFormationClient) -> Optional[Dict[str, Any]]:
    try:
        stacks = cfn.describe_stacks(StackName=NETWORK_STACK_NAME)["Stacks"]
    except ClientError as error:
        if "does not exist" in str(error):
            return None
        raise
    return dict(stacks[0]) if stacks else None


def _failure_reason(cfn: CloudFormationClient) -> str:
    """The first resource failure of the stack, oldest first."""
    events = cfn.describe_stack_events(StackName=NETWORK_STACK_NAME)["StackEvents"]
    for event in reversed(events):
        if str(event.get("ResourceStatus", "")).endswith("_FAILED"):
            return (
                f"{event.get('LogicalResourceId')}: "
                f"{event.get('ResourceStatusReason', 'no reason given')}"
            )
    return "no failed resource found in the stack events"


def ensure_network_stack(
    cfn: CloudFormationClient,
    region: str,
    template_body: str,
    parameters: List[Dict[str, str]],
) -> str:
    """Create the Region's stack if it doesn't exist and return its status.

    :raises NetworkConfigurationError: for a failed stack, or one in any
        other state than CREATE_IN_PROGRESS or CREATE_COMPLETE.
    """
    stack = _describe_stack(cfn)
    if stack is None:
        cfn.create_stack(
            StackName=NETWORK_STACK_NAME,
            TemplateBody=template_body,
            Parameters=parameters,
            Capabilities=["CAPABILITY_NAMED_IAM"],
            OnFailure="ROLLBACK",
            Tags=[{"Key": "managed_by", "Value": "AFT"}],
        )
        logger.info(
            f"Started {NETWORK_STACK_NAME} in {sanitize_input_for_logging(region)}"
        )
        return "CREATE_IN_PROGRESS"

    status = str(stack["StackStatus"])
    if status in _FAILED_STATUSES:
        raise NetworkConfigurationError(
            f"Creating the VPC stack {NETWORK_STACK_NAME} in {region} failed "
            f"({status}): {_failure_reason(cfn)}"
        )
    if status in ("CREATE_IN_PROGRESS", "CREATE_COMPLETE"):
        return status
    raise NetworkConfigurationError(
        f"The VPC stack {NETWORK_STACK_NAME} in {region} is in {status}"
    )


def configure_network(
    target_account_session: Session,
    account_id: str,
    partition: str,
    config: NetworkConfig,
    regions: List[str],
    template_body: str,
) -> Dict[str, Any]:
    """Create the flow logs role and the VPC stack in every Region, or check
    the stacks; ``pending`` while any stack is still in progress."""
    flow_logs_role_arn = ensure_flow_logs_role(
        target_account_session.client("iam"), partition, account_id
    )
    statuses: Dict[str, str] = {}
    for region in regions:
        cfn = target_account_session.client("cloudformation", region_name=region)
        ec2 = target_account_session.client("ec2", region_name=region)
        azs = az_count(config, region)
        statuses[region] = ensure_network_stack(
            cfn,
            region,
            template_body,
            stack_parameters(
                config, availability_zones(ec2, region, azs), azs, flow_logs_role_arn
            ),
        )
    pending = any(status != "CREATE_COMPLETE" for status in statuses.values())
    return {"skipped": False, "pending": pending, "regions": statuses}
