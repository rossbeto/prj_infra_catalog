"""What has been provisioned: one entry per applied instance."""

from collections.abc import Mapping
from dataclasses import dataclass
from datetime import datetime

from ppctl.domain.request import StackKey


@dataclass(frozen=True)
class Instance:
    key: StackKey
    product: str
    version: str
    applied_at: datetime
    outputs: Mapping[str, object]
