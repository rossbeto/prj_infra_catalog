"""Catalog adapter: reads products/*/product.yaml into domain Products (using pydantic)."""

from pathlib import Path
from typing import Literal

import yaml
from pydantic import BaseModel, ConfigDict, ValidationError

from ppctl.domain.catalog import InputSpec, Product, Version
from ppctl.domain.errors import ConfigurationError


class _Input(BaseModel):
    model_config = ConfigDict(extra="forbid")
    type: Literal["string", "int", "bool", "enum"]
    required: bool = False
    default: str | int | bool | None = None
    pattern: str | None = None
    values: list[str] = []
    min: int | None = None
    max: int | None = None
    description: str = ""


class _Manifest(BaseModel):
    model_config = ConfigDict(extra="forbid")
    name: str
    version: str
    lifecycle: Literal["experimental", "ga", "deprecated"]
    summary: str
    owner: str
    support: str
    inputs: dict[str, _Input]
    guardrails: list[str]
    outputs: list[str]


class YamlCatalog:
    def __init__(self, products_dir: Path) -> None:
        self._products_dir = products_dir

    def products(self) -> list[Product]:
        return [self._load(path) for path in sorted(self._products_dir.glob("*/product.yaml"))]

    @staticmethod
    def _load(path: Path) -> Product:
        try:
            manifest = _Manifest.model_validate(yaml.safe_load(path.read_text()))
            version = Version.parse(manifest.version)
        except (yaml.YAMLError, ValidationError, ValueError) as error:
            raise ConfigurationError(f"invalid product contract {path}: {error}") from error
        return Product(
            name=manifest.name,
            version=version,
            lifecycle=manifest.lifecycle,
            summary=manifest.summary,
            inputs=tuple(
                InputSpec(
                    name=name,
                    type=spec.type,
                    required=spec.required,
                    default=spec.default,
                    pattern=spec.pattern,
                    values=tuple(spec.values),
                    min=spec.min,
                    max=spec.max,
                    description=spec.description,
                )
                for name, spec in manifest.inputs.items()
            ),
            guardrails=tuple(manifest.guardrails),
            outputs=tuple(manifest.outputs),
            module_dir=str(path.parent),
        )
