"""Read a request file into a domain ProductRequest."""

from pathlib import Path
from typing import Literal

import yaml
from pydantic import BaseModel, ConfigDict, Field, ValidationError

from ppctl.domain.errors import InvalidRequest
from ppctl.domain.request import ProductRequest


class _Metadata(BaseModel):
    model_config = ConfigDict(extra="forbid")
    team: str
    name: str


class _Spec(BaseModel):
    model_config = ConfigDict(extra="forbid")
    product: str
    version: str | int
    environment: str
    inputs: dict[str, object] = {}


class _Request(BaseModel):
    model_config = ConfigDict(extra="forbid")
    api_version: Literal["platform-products/v1"] = Field(alias="apiVersion")
    kind: Literal["ProductRequest"]
    metadata: _Metadata
    spec: _Spec


def load_request(path: Path) -> ProductRequest:
    try:
        raw = yaml.safe_load(path.read_text())
    except OSError as error:
        raise InvalidRequest([f"{path}: cannot read: {error.strerror}"]) from error
    except yaml.MarkedYAMLError as error:
        line = error.problem_mark.line + 1 if error.problem_mark else "?"
        raise InvalidRequest([f"{path}:{line}: invalid YAML: {error.problem}"]) from error
    try:
        request = _Request.model_validate(raw)
    except ValidationError as error:
        raise InvalidRequest(
            [f"{path}: {'.'.join(str(p) for p in e['loc']) or 'request'}: {e['msg']}" for e in error.errors()]
        ) from error
    major = str(request.spec.version)
    if not major.isdigit():
        raise InvalidRequest([f'{path}: spec.version: name a major version, e.g. "1" (got {major!r})'])
    return ProductRequest(
        team=request.metadata.team,
        name=request.metadata.name,
        product=request.spec.product,
        major=int(major),
        environment=request.spec.environment,
        inputs=dict(request.spec.inputs),
    )
