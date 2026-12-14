"""Who runs which product version where."""

from ppctl.domain.inventory import Instance
from ppctl.ports import Inventory


class InventoryService:
    def __init__(self, inventory: Inventory) -> None:
        self._inventory = inventory

    def list(self, *, team: str | None = None, environment: str | None = None) -> list[Instance]:
        return sorted(
            (
                i
                for i in self._inventory.list()
                if (team is None or i.key.team == team)
                and (environment is None or i.key.environment == environment)
            ),
            key=lambda i: i.key,
        )
