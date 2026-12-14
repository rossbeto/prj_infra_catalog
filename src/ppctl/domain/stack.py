"""Turn a validated request into the stack to render: team inputs + platform-owned inputs."""

from collections.abc import Mapping
from dataclasses import dataclass

from ppctl.domain.catalog import Product
from ppctl.domain.directory import Environment, Team
from ppctl.domain.request import ProductRequest, StackKey

# Module variables only the platform sets (changes/0002 #1: the module reads its own version).
PLATFORM_OWNED = ("team", "environment", "cost_center", "alarm_topic_arn")


@dataclass(frozen=True)
class StackSpec:
    key: StackKey
    product: Product
    environment: Environment
    module_inputs: Mapping[str, object]


def build_stack(
    request: ProductRequest,
    product: Product,
    team: Team,
    environment: Environment,
    team_inputs: Mapping[str, object],
) -> StackSpec:
    clash = set(team_inputs) & set(PLATFORM_OWNED)
    if clash:  # validate_inputs makes this impossible; asserted so a contract bug can't leak through
        raise ValueError(f"team inputs may not set platform-owned inputs: {sorted(clash)}")
    platform_inputs = {"team": team.name, "environment": environment.name, "cost_center": team.cost_center}
    return StackSpec(
        key=request.key,
        product=product,
        environment=environment,
        module_inputs={**platform_inputs, **team_inputs},
    )
