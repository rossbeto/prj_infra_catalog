"""Domain errors. Will be translated to an exit code"""

from collections.abc import Sequence


class PpctlError(Exception):
    """Base class for every error ppctl reports to a user."""


class InvalidRequest(PpctlError):
    """The request can't be served as written. Carries every problem, so a team fixes all in one go."""

    def __init__(self, problems: Sequence[str]) -> None:
        self.problems = tuple(problems)
        super().__init__("; ".join(self.problems))


class ConfigurationError(PpctlError):
    """The platform's own configuration (settings, catalog, teams, environments) is invalid."""


class ToolError(PpctlError):
    """Terraform or the policy engine failed (not a policy decision)."""


class GuardRefused(PpctlError):
    """Refused before any tool ran: protected environment, or real AWS without explicit permission."""


class PolicyDenied(PpctlError):
    """The plan-time policy gate denied the change."""

    def __init__(self, messages: Sequence[str]) -> None:
        self.messages = tuple(messages)
        super().__init__("; ".join(self.messages))
