"""Config tests: strict PPCTL_* namespace and safe defaults."""

from pathlib import Path

import pytest

from ppctl.config import DEFAULT_EMULATOR_ENDPOINT, PpctlSettings, UnknownSettingError, reject_unknown_env


def test_unknown_ppctl_env_var_rejected_with_suggestion() -> None:
    with pytest.raises(UnknownSettingError, match="did you mean PPCTL_ALLOW_REAL_AWS"):
        reject_unknown_env({"PPCTL_ALLOW_REAL_AWZ": "yes"})


def test_unrelated_env_vars_ignored() -> None:
    reject_unknown_env({"PATH": "/bin", "AWS_REGION": "eu-west-1", "PPCTL_TERRAFORM_BIN": "tf"})


def test_defaults_point_at_local_emulator() -> None:
    settings = PpctlSettings.from_environ({})
    assert settings.emulator_endpoint == DEFAULT_EMULATOR_ENDPOINT == "http://127.0.0.1:16566"
    assert settings.allow_real_aws is False
    assert settings.conftest_mode == "docker"


def test_values_read_from_mapping() -> None:
    settings = PpctlSettings.from_environ(
        {"PPCTL_REPO_ROOT": "/repo", "PPCTL_ALLOW_REAL_AWS": "yes", "PPCTL_CONFTEST_MODE": "local"}
    )
    assert settings.repo_root == Path("/repo")
    assert settings.allow_real_aws is True
    assert settings.conftest_mode == "local"


def test_from_process_environment(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setenv("PPCTL_TERRAFORM_BIN", "/usr/local/bin/terraform")
    assert PpctlSettings.from_environ().terraform_bin == "/usr/local/bin/terraform"


def test_unknown_var_in_process_environment_rejected(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setenv("PPCTL_NOPE", "1")
    with pytest.raises(UnknownSettingError, match="known:"):
        PpctlSettings.from_environ()
