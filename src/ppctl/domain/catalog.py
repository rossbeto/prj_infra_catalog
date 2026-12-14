"""Products, versions and contract (product.yaml)"""

import difflib
import re
from collections.abc import Mapping, Sequence
from dataclasses import dataclass
from typing import Literal

from ppctl.domain.errors import InvalidRequest

InputType = Literal["string", "int", "bool", "enum"]
Lifecycle = Literal["experimental", "ga", "deprecated"]

_SEMVER = re.compile(r"^(\d+)\.(\d+)\.(\d+)$")


@dataclass(frozen=True, order=True)
class Version:
    major: int
    minor: int
    patch: int

    @classmethod
    def parse(cls, text: str) -> "Version":
        match = _SEMVER.match(text)
        if not match:
            raise ValueError(f"not a semantic version: {text!r}")
        major, minor, patch = (int(part) for part in match.groups())
        return cls(major, minor, patch)

    def __str__(self) -> str:
        return f"{self.major}.{self.minor}.{self.patch}"


@dataclass(frozen=True)
class InputSpec:
    """One team-settable input of a product."""

    name: str
    type: InputType
    required: bool = False
    default: object | None = None
    pattern: str | None = None
    values: tuple[str, ...] = ()
    min: int | None = None
    max: int | None = None
    description: str = ""


@dataclass(frozen=True)
class Product:
    name: str
    version: Version
    lifecycle: Lifecycle
    summary: str
    inputs: tuple[InputSpec, ...]
    guardrails: tuple[str, ...]
    outputs: tuple[str, ...]
    module_dir: str  # where the Terraform module lives; adapters turn it into a module source


def validate_inputs(product: Product, given: Mapping[str, object]) -> tuple[dict[str, object], list[str]]:
    """Check team inputs against the product contract; return (inputs with defaults applied, problems)."""
    known = {spec.name: spec for spec in product.inputs}
    problems: list[str] = []
    for key in sorted(given):
        if key not in known:
            close = difflib.get_close_matches(key, list(known), n=1)
            hint = f": did you mean '{close[0]}'?" if close else f" (inputs: {', '.join(sorted(known))})"
            problems.append(f"'{key}' is not an input of {product.name}{hint}")
    resolved: dict[str, object] = {}
    for spec in product.inputs:
        if spec.name in given:
            value = given[spec.name]
            problems.extend(_check(spec, value))
            resolved[spec.name] = value
        elif spec.required:
            problems.append(f"input '{spec.name}' is required")
        elif spec.default is not None:
            resolved[spec.name] = spec.default
    return resolved, problems


def _check(spec: InputSpec, value: object) -> list[str]:
    where = f"input '{spec.name}'"
    if spec.type == "bool":
        return [] if isinstance(value, bool) else [f"{where} must be true or false, not {value!r}"]
    if spec.type == "int":
        if isinstance(value, bool) or not isinstance(value, int):
            return [f"{where} must be a whole number, not {value!r}"]
        if (spec.min is not None and value < spec.min) or (spec.max is not None and value > spec.max):
            return [f"{where} must be between {spec.min} and {spec.max}, not {value}"]
        return []
    if not isinstance(value, str):
        return [f"{where} must be text, not {value!r}"]
    if spec.type == "enum" and value not in spec.values:
        return [f"{where} must be one of {', '.join(spec.values)}, not {value!r}"]
    if spec.pattern and not re.fullmatch(spec.pattern, value):
        return [f"{where} {value!r} does not match {spec.pattern}"]
    return []


def versions_of(products: Sequence[Product], name: str) -> list[Product]:
    """All catalog versions of `name`; an unknown name fails with a "did you mean" hint."""
    candidates = [p for p in products if p.name == name]
    if not candidates:
        close = difflib.get_close_matches(name, sorted({p.name for p in products}), n=1)
        hint = f": did you mean '{close[0]}'?" if close else ""
        raise InvalidRequest([f"unknown product '{name}'{hint}"])
    return candidates


def resolve_version(products: Sequence[Product], name: str, major: int) -> Product:
    """The newest version of `name` within `major` (a request names a major; minors are compatible)."""
    candidates = versions_of(products, name)
    matching = [p for p in candidates if p.version.major == major]
    if not matching:
        offered = ", ".join(str(p.version) for p in sorted(candidates, key=lambda p: p.version))
        raise InvalidRequest([f"{name} has no major version {major} (available: {offered})"])
    return max(matching, key=lambda p: p.version)


def lifecycle_warnings(product: Product) -> list[str]:
    if product.lifecycle == "deprecated":
        return [f"{product.name} {product.version} is deprecated: plan a move to its successor"]
    if product.lifecycle == "experimental":
        return [f"{product.name} {product.version} is experimental: no compatibility promise"]
    return []
