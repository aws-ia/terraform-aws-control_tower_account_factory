# Copyright Amazon.com, Inc. or its affiliates. All rights reserved.
# SPDX-License-Identifier: Apache-2.0
#
"""CreateAccount step of the aft-organizations-account-provisioning SFN.

Checks the managed OU and the network configuration, then submits the asynchronous Organizations
CreateAccount (or picks up the request this execution already submitted) and
returns the request Id for the state machine to poll.
"""

import inspect
import logging
from typing import TYPE_CHECKING, Any, Dict

from aft_common.account_provisioning_framework import ProvisionRoles
from aft_common.auth import AuthClient
from aft_common.constants import SSM_PARAM_VENDED_ACCOUNT_NETWORK
from aft_common.control_tower import ControlTowerFacade
from aft_common.logger import configure_aft_logger
from aft_common.network_configuration import (
    NetworkConfigurationError,
    check_network_config,
    parse_network_config,
)
from aft_common.organizations import OrganizationsAgent
from aft_common.organizations_provisioning import (
    InvalidAccountRequestError,
    start_create_account,
)
from aft_common.ssm import get_ssm_parameter_value
from boto3.session import Session

if TYPE_CHECKING:
    from aws_lambda_powertools.utilities.typing import LambdaContext
else:
    LambdaContext = object

configure_aft_logger()
logger = logging.getLogger("aft")


def check_network_before_create(
    aft_management_session: Session, ct_facade: ControlTowerFacade
) -> None:
    """Fail the request before any account exists when the VPC that
    ConfigureNetwork would create can't be created."""
    config = parse_network_config(
        get_ssm_parameter_value(
            aft_management_session, SSM_PARAM_VENDED_ACCOUNT_NETWORK
        )
    )
    if config is None:
        return
    try:
        check_network_config(config, ct_facade.get_governed_regions())
    except NetworkConfigurationError as error:
        raise InvalidAccountRequestError(str(error)) from error


def lambda_handler(event: Dict[str, Any], context: LambdaContext) -> Dict[str, Any]:
    auth = AuthClient()
    try:
        ct_parameters = event.get("control_tower_parameters", {})
        account_name = ct_parameters.get("AccountName")
        account_email = ct_parameters.get("AccountEmail")
        managed_ou = ct_parameters.get("ManagedOrganizationalUnit")
        if not account_name or not account_email or not managed_ou:
            raise ValueError(
                "event['control_tower_parameters'] must contain "
                "'AccountName', 'AccountEmail' and 'ManagedOrganizationalUnit'"
            )
        ct_management_session = auth.get_ct_management_session(
            role_name=ProvisionRoles.SERVICE_ROLE_NAME
        )
        orgs_agent = OrganizationsAgent(ct_management_session)
        ct_facade = ControlTowerFacade(ct_management_session=ct_management_session)
        check_network_before_create(auth.get_aft_management_session(), ct_facade)
        return start_create_account(
            orgs_agent=orgs_agent, ct_facade=ct_facade, request=event
        )
    except Exception as error:
        logger.exception(
            {
                "FILE": __file__.split("/")[-1],
                "METHOD": inspect.stack()[0][3],
                "EXCEPTION": str(error),
            }
        )
        raise
