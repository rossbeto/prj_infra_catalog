"""What an app team asks for."""

from collections.abc import Mapping
from dataclasses import dataclass, field


@dataclass(frozen=True, order=True)
class StackKey:
    """Identifies one instance: one Terraform stack and one inventory entry."""

    environment: str
    team: str
    name: str

    def __str__(self) -> str:
        return f"{self.environment}/{self.team}/{self.name}"


@dataclass(frozen=True)
class ProductRequest:
    team: str
    name: str  # instance name; also the product's `name` input
    product: str
    major: int
    environment: str
    inputs: Mapping[str, object] = field(default_factory=dict)

    @property
    def key(self) -> StackKey:
        return StackKey(self.environment, self.team, self.name)
