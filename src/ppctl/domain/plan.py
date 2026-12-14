"""The result of a Terraform plan"""

from collections.abc import Iterable, Sequence
from dataclasses import dataclass
from pathlib import Path


@dataclass(frozen=True)
class PlanSummary:
    add: int = 0
    change: int = 0
    destroy: int = 0
    replace: int = 0

    @property
    def has_changes(self) -> bool:
        return any((self.add, self.change, self.destroy, self.replace))


@dataclass(frozen=True)
class PlanResult:
    stack_dir: Path
    plan_file: Path  # the saved plan: apply uses exactly this
    json_file: Path  # `terraform show -json` of it: what the policy gate reads
    summary: PlanSummary


def summarize(actions: Iterable[Sequence[str]]) -> PlanSummary:
    """Count resource changes from plan JSON `change.actions` lists (no-op and read are ignored)."""
    add = change = destroy = replace = 0
    for acts in actions:
        if "create" in acts and "delete" in acts:
            replace += 1
        elif "create" in acts:
            add += 1
        elif "update" in acts:
            change += 1
        elif "delete" in acts:
            destroy += 1
    return PlanSummary(add=add, change=change, destroy=destroy, replace=replace)
