"""UI layer: parse arguments, call one service method, print the result, map errors to exit codes.

Must not import `ppctl.adapters` (import-linter `cli-no-adapters`): services come from `ppctl.wiring`.
"""

from collections.abc import Iterator
from contextlib import contextmanager
from pathlib import Path
from typing import Annotated

import typer
from rich.console import Console
from rich.table import Table

from ppctl import __version__
from ppctl.domain.errors import (
    ConfigurationError,
    GuardRefused,
    InvalidRequest,
    PolicyDenied,
    PpctlError,
    ToolError,
)
from ppctl.domain.plan import PlanSummary
from ppctl.domain.policy import GateDecision
from ppctl.services.provisioning_service import PlanOutcome
from ppctl.wiring import Services, build_services

# Exit codes (docs/architecture.md): the only place errors become numbers.
EXIT_CODES: dict[type[PpctlError], int] = {
    InvalidRequest: 1,
    ConfigurationError: 1,
    PolicyDenied: 2,
    ToolError: 3,
    GuardRefused: 4,
}

app = typer.Typer(
    name="ppctl",
    help="Self-service AWS platform products: request -> validate -> plan -> policy gate -> apply.",
    no_args_is_help=True,
    add_completion=False,
)
catalog_app = typer.Typer(help="Browse the product catalog.", no_args_is_help=True)
request_app = typer.Typer(help="Check a request file.", no_args_is_help=True)
app.add_typer(catalog_app, name="catalog")
app.add_typer(request_app, name="request")

RequestFile = Annotated[
    Path, typer.Argument(help="Request file, e.g. requests/payments/invoices-bucket.yaml")
]


def _out() -> Console:
    return Console(highlight=False, soft_wrap=True)


def _err() -> Console:
    return Console(stderr=True, highlight=False, soft_wrap=True)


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


@contextmanager
def _services(ctx: typer.Context) -> Iterator[Services]:
    """Services from the context (tests) or from wiring; every PpctlError becomes its exit code here."""
    try:
        services = ctx.obj if isinstance(ctx.obj, Services) else build_services()
        yield services
    except PpctlError as error:
        _report(error)
        raise typer.Exit(EXIT_CODES.get(type(error), 3)) from None


def _report(error: PpctlError) -> None:
    err = _err()
    if isinstance(error, InvalidRequest):
        err.print(f"[red]invalid request[/red] ({len(error.problems)} problem(s)):")
        for problem in error.problems:
            err.print(f"  - {problem}")
    elif isinstance(error, PolicyDenied):
        err.print("[red]denied by policy[/red]:")
        for message in error.messages:
            err.print(f"  - {message}")
    elif isinstance(error, GuardRefused):
        err.print(f"[red]refused[/red]: {error}")
    else:
        err.print(f"[red]error[/red]: {error}")


# ---- catalog -------------------------------------------------------------------------------------------


@catalog_app.command("list")
def catalog_list(ctx: typer.Context) -> None:
    """List the products teams can request."""
    with _services(ctx) as services:
        table = Table("product", "version", "lifecycle", "summary", title="Platform products")
        for product in services.catalog.list():
            table.add_row(product.name, str(product.version), product.lifecycle, product.summary)
        _out().print(table)


@catalog_app.command("show")
def catalog_show(ctx: typer.Context, name: str) -> None:
    """Show what a product offers: the inputs you choose, the guardrails you get, the outputs."""
    with _services(ctx) as services:
        product = services.catalog.show(name)
        out = _out()
        out.print(f"[bold]{product.name} {product.version}[/bold] ({product.lifecycle}): {product.summary}")
        table = Table("input", "type", "default", "allowed", title="You choose")
        for spec in product.inputs:
            allowed = ", ".join(spec.values) or spec.pattern or (f"{spec.min}-{spec.max}" if spec.min else "")
            default = "required" if spec.required else str(spec.default)
            table.add_row(spec.name, spec.type, default, allowed)
        out.print(table)
        out.print("[bold]Fixed for you (guardrails)[/bold]")
        for guardrail in product.guardrails:
            out.print(f"  - {guardrail}")
        out.print(f"[bold]Outputs[/bold]: {', '.join(product.outputs)}")


# ---- requests ------------------------------------------------------------------------------------------


@request_app.command("validate")
def request_validate(ctx: typer.Context, file: RequestFile) -> None:
    """Validate a request against the catalog, the team registry and the environments (no Terraform)."""
    with _services(ctx) as services:
        prepared = services.requests.prepare(services.load_request(file))
        stack = prepared.stack
        out = _out()
        out.print(f"[green]valid[/green]: {stack.key} -> {stack.product.name} {stack.product.version}")
        out.print(f"  account {stack.environment.account_id} ({stack.environment.target})")
        for name, value in stack.module_inputs.items():
            out.print(f"  {name} = {value!r}")
        _print_warnings(prepared.warnings)


@app.command("plan")
def plan(ctx: typer.Context, file: RequestFile) -> None:
    """Validate, render, plan and run the policy gate. Changes nothing. Exit 2 if the policy denies."""
    with _services(ctx) as services:
        outcome = services.provisioning.plan(services.load_request(file))
        _print_plan(outcome)  # the findings are printed here already: only the exit code is left to set
        if not outcome.decision.allowed:
            raise typer.Exit(EXIT_CODES[PolicyDenied])


@app.command("apply")
def apply(ctx: typer.Context, file: RequestFile) -> None:
    """Plan, run the policy gate, apply exactly the checked plan, record the instance in the inventory."""
    with _services(ctx) as services:
        request = services.load_request(file)
        _out().print(f"applying {request.key} (can take a minute on the emulator) ...")
        outcome = services.provisioning.apply(request)
        _print_plan(outcome.planned)
        out = _out()
        out.print(f"[green]applied[/green] {outcome.planned.prepared.stack.key}")
        for name, value in outcome.outputs.items():
            text = str(value)
            out.print(f"  {name} = {text if len(text) <= 90 else text[:87] + '...'}")


@app.command("destroy")
def destroy(ctx: typer.Context, file: RequestFile) -> None:
    """Destroy an instance (never in a protected environment) and remove it from the inventory."""
    with _services(ctx) as services:
        outcome = services.provisioning.destroy(services.load_request(file))
        _print_plan(outcome)
        _out().print(f"[green]destroyed[/green] {outcome.prepared.stack.key}")


@app.command("inventory")
def inventory(
    ctx: typer.Context,
    team: Annotated[str | None, typer.Option(help="Only this team.")] = None,
    env: Annotated[str | None, typer.Option(help="Only this environment.")] = None,
) -> None:
    """Which team runs which product version in which environment."""
    with _services(ctx) as services:
        table = Table(
            "environment", "team", "name", "product", "version", "applied at (UTC)", title="Inventory"
        )
        for item in services.inventory.list(team=team, environment=env):
            key = item.key
            when = item.applied_at.strftime("%Y-%m-%d %H:%M")
            table.add_row(key.environment, key.team, key.name, item.product, item.version, when)
        _out().print(table)


# ---- output helpers ------------------------------------------------------------------------------------


def _print_plan(outcome: PlanOutcome) -> None:
    stack = outcome.prepared.stack
    out = _out()
    out.print(
        f"[bold]{stack.key}[/bold]: {stack.product.name} {stack.product.version} "
        f"in account {stack.environment.account_id}"
    )
    out.print(f"  plan: {_summary(outcome.plan.summary)}")
    _print_decision(outcome.decision)
    _print_warnings(outcome.prepared.warnings)


def _summary(summary: PlanSummary) -> str:
    if not summary.has_changes:
        return "no changes"
    parts = [("add", summary.add), ("change", summary.change), ("replace", summary.replace),
             ("destroy", summary.destroy)]  # fmt: skip
    return ", ".join(f"{count} to {verb}" for verb, count in parts if count)


def _print_decision(decision: GateDecision) -> None:
    out = _out()
    if decision.allowed:
        out.print("  policy: [green]passed[/green]")
    else:
        out.print(f"  policy: [red]DENIED[/red] ({len(decision.denies)} finding(s))")
        for finding in decision.denies:
            out.print(f"    [red]x[/red] {finding.message}")
    for finding in decision.warnings:
        out.print(f"    [yellow]![/yellow] {finding.message}")


def _print_warnings(warnings: tuple[str, ...]) -> None:
    for warning in warnings:
        _out().print(f"  [yellow]warning[/yellow]: {warning}")


def main() -> None:
    app()
