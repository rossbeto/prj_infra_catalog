"""Typed configuration: the only place `PPCTL_*` environment variables are read.

pydantic-settings ignores unknown environment variables even with `extra="forbid"` (it only sees the fields it
knows), so a typo like `PPCTL_ALLOW_REAL_AWZ=yes` would be silently ignored. `reject_unknown_env` scans the
whole `PPCTL_` namespace and fails with a suggestion instead.
"""

import difflib
import os
from collections.abc import Mapping
from pathlib import Path
from typing import Literal, Self
from urllib.parse import urlparse

from pydantic import field_validator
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
    plugin_cache_dir: Path = Path.home() / ".cache" / "aws-platform-products" / "terraform-plugins"

    @field_validator("emulator_endpoint")
    @classmethod
    def _endpoint_is_local(cls, value: str) -> str:
        """The emulator endpoint must be loopback: a typo must never send emulator credentials elsewhere."""
        host = urlparse(value).hostname
        if host not in {"127.0.0.1", "localhost", "::1"}:
            raise ValueError(f"emulator endpoint must be on 127.0.0.1 or localhost, not {host!r}")
        return value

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
