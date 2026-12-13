"""UI layer: parse arguments, call one service method, print the result and map errors to exit codes.

This module must not import `ppctl.adapters` (import-linter `cli-no-adapters`).
"""

from typing import Annotated

import typer

from ppctl import __version__

app = typer.Typer(
    name="ppctl",
    help="Self-service AWS platform products: request -> validate -> plan -> apply.",
    no_args_is_help=True,
    add_completion=False,
)


def _print_version(value: bool) -> None:
    if value:
        typer.echo(f"ppctl {__version__}")
        raise typer.Exit()


@app.callback(invoke_without_command=True)
def root(
    version: Annotated[
        bool,
        typer.Option("--version", help="Print the version and exit.", callback=_print_version, is_eager=True),
    ] = False,
) -> None:
    """ppctl: request a platform product with a small YAML file."""


def main() -> None:
    app()
