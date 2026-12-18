# Copyright Amazon.com, Inc. or its affiliates. All rights reserved.
# SPDX-License-Identifier: Apache-2.0
#
"""Create the VPC of a new account, like Control Tower Account Factory.

Step of the CreateAccount branch only, after governance validation and before
the lifecycle event. Skipped when ``/aft/config/vended-account-network`` is
"null". The state machine runs it again while it returns ``pending``. A failed
stack raises NetworkConfigurationError, which fails the account request; AFT
does not run this step again for the account.
"""

import inspect
import logging
import os
from typing import TYPE_CHECKING, Any, Dict

from aft_common.account_provisioning_framework import ProvisionRoles
from aft_common.aft_utils import get_aws_partition, sanitize_input_for_logging
from aft_common.auth import AuthClient
from aft_common.constants import SSM_PARAM_VENDED_ACCOUNT_NETWORK
from aft_common.control_tower import ControlTowerFacade
from aft_common.logger import configure_aft_logger
from aft_common.network_configuration import (
    check_network_config,
    configure_network,
    parse_network_config,
)
from aft_common.ssm import get_ssm_parameter_value

if TYPE_CHECKING:
    from aws_lambda_powertools.utilities.typing import LambdaContext
else:
    LambdaContext = object

configure_aft_logger()
logger = logging.getLogger("aft")

TEMPLATE_PATH = os.path.join(
    os.path.dirname(__file__), "templates", "vended_account_vpc.yaml"
)


def lambda_handler(event: Dict[str, Any], context: LambdaContext) -> Dict[str, Any]:
    auth = AuthClient()
    try:
        aft_management_session = auth.get_aft_management_session()
        config = parse_network_config(
            get_ssm_parameter_value(
                aft_management_session, SSM_PARAM_VENDED_ACCOUNT_NETWORK
            )
        )
        if config is None:
            logger.info("Network configuration for new accounts is off; skipping")
            return {"skipped": True, "pending": False}

        account_id = str(event["move"]["account_id"])
        ct_management_session = auth.get_ct_management_session(
            role_name=ProvisionRoles.SERVICE_ROLE_NAME
        )
        regions = check_network_config(
            config,
            ControlTowerFacade(
                ct_management_session=ct_management_session
            ).get_governed_regions(),
        )
        target_account_session = auth.get_target_account_session(
            account_id=account_id,
            hub_session=ct_management_session,
            role_name=AuthClient.CONTROL_TOWER_EXECUTION_ROLE_NAME,
        )
        with open(TEMPLATE_PATH) as template:
            template_body = template.read()
        result = configure_network(
            target_account_session=target_account_session,
            account_id=account_id,
            partition=get_aws_partition(ct_management_session),
            config=config,
            regions=regions,
            template_body=template_body,
        )
        logger.info(
            f"VPC of account {sanitize_input_for_logging(account_id)}: "
            f"{sanitize_input_for_logging(result['regions'])}"
        )
        return result
    except Exception as error:
        # No notification here: the state machine retries this step and
        # sends one notification if the execution fails.
        logger.exception(
            {
                "FILE": __file__.split("/")[-1],
                "METHOD": inspect.stack()[0][3],
                "EXCEPTION": sanitize_input_for_logging(error),
            }
        )
        raise
