"""Inventory adapter: temp file + rename"""

import json
import os
import tempfile
from collections.abc import Sequence
from datetime import datetime
from pathlib import Path

from ppctl.domain.inventory import Instance
from ppctl.domain.request import StackKey


class JsonInventory:
    def __init__(self, path: Path) -> None:
        self._path = path

    def list(self) -> list[Instance]:
        if not self._path.exists():
            return []
        return [_decode(item) for item in json.loads(self._path.read_text())["instances"]]

    def record(self, instance: Instance) -> None:
        self._save([*(i for i in self.list() if i.key != instance.key), instance])

    def remove(self, key: StackKey) -> None:
        self._save([i for i in self.list() if i.key != key])

    def _save(self, instances: Sequence[Instance]) -> None:
        self._path.parent.mkdir(parents=True, exist_ok=True)
        body = json.dumps(
            {"instances": [_encode(i) for i in sorted(instances, key=lambda i: i.key)]}, indent=2
        )
        fd, tmp = tempfile.mkstemp(dir=self._path.parent, prefix=".inventory-")
        with os.fdopen(fd, "w") as handle:
            handle.write(body + "\n")
        os.replace(tmp, self._path)


def _encode(instance: Instance) -> dict[str, object]:
    return {
        "environment": instance.key.environment,
        "team": instance.key.team,
        "name": instance.key.name,
        "product": instance.product,
        "version": instance.version,
        "applied_at": instance.applied_at.isoformat(),
        "outputs": dict(instance.outputs),
    }


def _decode(item: dict[str, object]) -> Instance:
    return Instance(
        key=StackKey(str(item["environment"]), str(item["team"]), str(item["name"])),
        product=str(item["product"]),
        version=str(item["version"]),
        applied_at=datetime.fromisoformat(str(item["applied_at"])),
        outputs=dict(item["outputs"]),  # type: ignore[call-overload]
    )
