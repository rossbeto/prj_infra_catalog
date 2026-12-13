"""Composition root: the only module that knows concrete adapter classes (filled in Phase 004)."""

from ppctl.config import PpctlSettings


def load_settings() -> PpctlSettings:
    """Read and validate the `PPCTL_*` configuration (fails fast on unknown variables)."""
    return PpctlSettings.from_environ()
