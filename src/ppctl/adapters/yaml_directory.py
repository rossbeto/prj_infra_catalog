"""Directory adapter: platform/teams.yaml and platform/environments.yaml."""

from functools import cached_property
from pathlib import Path
from typing import Literal

import yaml
from pydantic import BaseModel, ConfigDict, Field, ValidationError

from ppctl.domain.directory import Environment, Team
from ppctl.domain.errors import ConfigurationError


class _Team(BaseModel):
    model_config = ConfigDict(extra="forbid")
    cost_center: str = Field(pattern=r"^CC-[0-9]{4}$")
    allowed_environments: list[str]
    owners: list[str] = []


class _Environment(BaseModel):
    model_config = ConfigDict(extra="forbid")
    account_id: str = Field(pattern=r"^[0-9]{12}$")
    region: str
    target: Literal["emulator", "aws"]
    protected: bool = False


class _Teams(BaseModel):
    teams: dict[str, _Team]


class _Environments(BaseModel):
    environments: dict[str, _Environment]


class YamlDirectory:
    def __init__(self, platform_dir: Path) -> None:
        self._platform_dir = platform_dir

    def team(self, name: str) -> Team | None:
        return self._teams.get(name)

    def environment(self, name: str) -> Environment | None:
        return self._environments.get(name)

    @cached_property
    def _teams(self) -> dict[str, Team]:
        data = self._read("teams.yaml", _Teams)
        return {
            name: Team(name, t.cost_center, frozenset(t.allowed_environments))
            for name, t in data.teams.items()
        }

    @cached_property
    def _environments(self) -> dict[str, Environment]:
        data = self._read("environments.yaml", _Environments)
        return {
            name: Environment(name, e.account_id, e.region, e.target, e.protected)
            for name, e in data.environments.items()
        }

    def _read[M: BaseModel](self, file: str, model: type[M]) -> M:
        path = self._platform_dir / file
        try:
            return model.model_validate(yaml.safe_load(path.read_text()))
        except (OSError, yaml.YAMLError, ValidationError) as error:
            raise ConfigurationError(f"invalid platform configuration {path}: {error}") from error
