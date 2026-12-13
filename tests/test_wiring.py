"""The composition root reads settings through the strict config loader."""

import pytest

from ppctl.config import UnknownSettingError
from ppctl.wiring import load_settings


def test_load_settings_uses_strict_config(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setenv("PPCTL_TERRAFORM_BIN", "tf-test")
    assert load_settings().terraform_bin == "tf-test"
    monkeypatch.setenv("PPCTL_TERAFORM_BIN", "typo")
    with pytest.raises(UnknownSettingError, match="PPCTL_TERRAFORM_BIN"):
        load_settings()
