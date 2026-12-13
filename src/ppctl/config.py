"""Typed configuration: the only place `PPCTL_*` environment variables are read.
"""

import difflib
import os
from collections.abc import Mapping
from pathlib import Path
from typing import Literal, Self

from pydantic_settings import BaseSettings, SettingsConfigDict

PREFIX = "PPCTL_"
DEFAULT_EMULATOR_ENDPOINT = "http://127.0.0.1:16566"


class UnknownSettingError(ValueError):
    """A `PPCTL_*` variable that no setting matches."""


class PpctlSettings(BaseSettings):
    model_config = SettingsConfigDict(env_prefix=PREFIX, extra="forbid", frozen=True)

    repo_root: Path = Path()
    terraform_bin: str = "terraform"
    conftest_mode: Literal["docker", "local"] = "docker"
    emulator_endpoint: str = DEFAULT_EMULATOR_ENDPOINT
    allow_real_aws: bool = False

    @classmethod
    def known_variables(cls) -> list[str]:
        return [PREFIX + name.upper() for name in cls.model_fields]

    @classmethod
    def from_environ(cls, environ: Mapping[str, str] | None = None) -> Self:
        env = os.environ if environ is None else environ
        reject_unknown_env(env)
        if environ is None:
            return cls()
        values = {
            name: env[PREFIX + name.upper()] for name in cls.model_fields if PREFIX + name.upper() in env
        }
        return cls.model_validate(values)


def reject_unknown_env(environ: Mapping[str, str]) -> None:
    known = PpctlSettings.known_variables()
    for key in sorted(environ):
        if key.startswith(PREFIX) and key not in known:
            close = difflib.get_close_matches(key, known, n=1)
            hint = f": did you mean {close[0]}?" if close else f" (known: {', '.join(known)})"
            raise UnknownSettingError(f"unknown setting {key}{hint}")
