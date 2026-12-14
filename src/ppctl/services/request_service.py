"""Validate a request against the catalog, the team registry and the environments; build its stack."""

from dataclasses import dataclass

from ppctl.domain.catalog import lifecycle_warnings, resolve_version, validate_inputs
from ppctl.domain.directory import check_team_environment
from ppctl.domain.errors import InvalidRequest
from ppctl.domain.request import ProductRequest
from ppctl.domain.stack import StackSpec, build_stack
from ppctl.ports import Catalog, Directory


@dataclass(frozen=True)
class PreparedRequest:
    stack: StackSpec
    warnings: tuple[str, ...]


class RequestService:
    def __init__(self, catalog: Catalog, directory: Directory) -> None:
        self._catalog = catalog
        self._directory = directory

    def prepare(self, request: ProductRequest) -> PreparedRequest:
        """Every problem is collected before raising, so a team sees them all at once."""
        problems: list[str] = []
        team = self._directory.team(request.team)
        if team is None:
            problems.append(f"unknown team '{request.team}'")
        environment = self._directory.environment(request.environment)
        if environment is None:
            problems.append(f"unknown environment '{request.environment}'")
        if team and environment:
            problems.extend(check_team_environment(team, environment))
        if "name" in request.inputs:
            problems.append("set the instance name in metadata.name, not in spec.inputs")

        try:
            product = resolve_version(self._catalog.products(), request.product, request.major)
        except InvalidRequest as error:
            raise InvalidRequest([*problems, *error.problems]) from None

        given = {**request.inputs, "name": request.name}
        team_inputs, input_problems = validate_inputs(product, given)
        problems.extend(input_problems)
        if problems or team is None or environment is None:
            raise InvalidRequest(problems)
        stack = build_stack(request, product, team, environment, team_inputs)
        return PreparedRequest(stack=stack, warnings=tuple(lifecycle_warnings(product)))
