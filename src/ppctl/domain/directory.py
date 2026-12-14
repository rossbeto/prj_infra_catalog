"""Teams and environments (accounts): the platform's registry"""

from dataclasses import dataclass
from typing import Literal

Target = Literal["emulator", "aws"]


@dataclass(frozen=True)
class Team:
    name: str
    cost_center: str
    allowed_environments: frozenset[str]


@dataclass(frozen=True)
class Environment:
    """One environment = one AWS account (D-09)."""

    name: str
    account_id: str
    region: str
    target: Target
    protected: bool  # no destroy, stricter policy (prod)


def check_team_environment(team: Team, environment: Environment) -> list[str]:
    if environment.name in team.allowed_environments:
        return []
    allowed = ", ".join(sorted(team.allowed_environments))
    return [f"team '{team.name}' may not use environment '{environment.name}' (allowed: {allowed})"]
