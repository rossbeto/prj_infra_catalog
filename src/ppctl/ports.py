"""Ports: the interfaces services depend on.

Implementations live in `ppctl.adapters`, fakes in `tests/fakes.py`. Protocols, so fakes need no inheritance.
"""

from collections.abc import Mapping, Sequence
from datetime import date, datetime
from pathlib import Path
from typing import Protocol

from ppctl.domain.catalog import Product
from ppctl.domain.directory import Environment, Team
from ppctl.domain.inventory import Instance
from ppctl.domain.plan import PlanResult
from ppctl.domain.policy import Finding
from ppctl.domain.request import StackKey
from ppctl.domain.stack import StackSpec


class Clock(Protocol):
    """Time comes through a port so that services and their tests are deterministic."""

    def now(self) -> datetime: ...


class Catalog(Protocol):
    def products(self) -> Sequence[Product]: ...


class Directory(Protocol):
    """Teams and environments; None when unknown (the service turns that into a request problem)."""

    def team(self, name: str) -> Team | None: ...

    def environment(self, name: str) -> Environment | None: ...


class Workspace(Protocol):
    def write(self, stack: StackSpec) -> Path:
        """Render the stack into its own directory and return that directory."""
        ...


class Terraform(Protocol):
    def plan(self, stack_dir: Path, *, destroy: bool = False) -> PlanResult: ...

    def apply(self, plan: PlanResult) -> Mapping[str, object]:
        """Apply exactly the saved plan; return the stack outputs."""
        ...


class PolicyEngine(Protocol):
    def evaluate(self, plan_json: Path, today: date) -> Sequence[Finding]: ...


class Inventory(Protocol):
    def record(self, instance: Instance) -> None: ...

    def remove(self, key: StackKey) -> None: ...

    def list(self) -> Sequence[Instance]: ...
