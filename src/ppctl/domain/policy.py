"""Policy findings and the gate decision - not use yet"""

from collections.abc import Iterable
from dataclasses import dataclass
from typing import Literal


@dataclass(frozen=True)
class Finding:
    rule: str  # e.g. "P-007"
    message: str  # the full message, starting with the rule id
    severity: Literal["deny", "warn"]


@dataclass(frozen=True)
class GateDecision:
    denies: tuple[Finding, ...]
    warnings: tuple[Finding, ...]

    @property
    def allowed(self) -> bool:
        return not self.denies


def gate(findings: Iterable[Finding]) -> GateDecision:
    items = tuple(findings)
    return GateDecision(
        denies=tuple(f for f in items if f.severity == "deny"),
        warnings=tuple(f for f in items if f.severity == "warn"),
    )
