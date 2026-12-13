"""Ports: the interfaces services depend on.
"""

from datetime import datetime
from typing import Protocol


class Clock(Protocol):
    """Time comes through a port so that services and their tests are deterministic."""

    def now(self) -> datetime: ...
