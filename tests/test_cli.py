"""CLI wiring tests: no network, no subprocess."""

from typer.testing import CliRunner

from ppctl import __version__
from ppctl.cli import app

runner = CliRunner()


def test_version_flag() -> None:
    result = runner.invoke(app, ["--version"])
    assert result.exit_code == 0
    assert result.stdout.strip() == f"ppctl {__version__}"
    assert __version__ == "0.1.0"


def test_help_works() -> None:
    result = runner.invoke(app, ["--help"])
    assert result.exit_code == 0
    assert "Self-service AWS platform products" in result.stdout
