"""Policy adapter: conftest on a plan JSON with policy/terraform and policy/data.

Docker mode runs conftest from the pinned image through scripts/tf.sh, which mounts only the repository: the
plan and the context data must be inside it (build/).
"""

import json
import subprocess
from datetime import date
from pathlib import Path
from typing import Literal

from ppctl.domain.errors import ToolError
from ppctl.domain.policy import Finding

from rich import inspect

class ConftestCli:
    def __init__(self, repo_root: Path, mode: Literal["docker", "local"], binary: str = "conftest") -> None:
        self._repo_root = repo_root
        self._command = [str(repo_root / "scripts" / "tf.sh"), "conftest"] if mode == "docker" else [binary]

    def evaluate(self, plan_json: Path, today: date) -> list[Finding]:
        # inspect(plan_json)
        context_dir = plan_json.parent / "policy-context"
        context_dir.mkdir(exist_ok=True)
        (context_dir / "policy_context.json").write_text(
            json.dumps({"policy_context": {"today": today.isoformat()}})
        )
        args = [
            "test", "--no-color", "--output", "json",
            "--policy", "policy/terraform", "--data", "policy/data",
            "--data", self._relative(context_dir), self._relative(plan_json),
        ]  # fmt: skip
        try:
            proc = subprocess.run(  # noqa: S603 (fixed command, no shell)
                [*self._command, *args], cwd=self._repo_root, capture_output=True, text=True, check=False
            )
        except OSError as error:
            raise ToolError(f"cannot run conftest: {error}") from error
        if proc.returncode not in (0, 1):  # 1 = the policy denied: a decision, not an error
            raise ToolError(f"conftest failed (exit {proc.returncode}): {proc.stderr.strip()[-500:]}")
        inspect(proc.stdout)
        return parse_results(proc.stdout)

    def _relative(self, path: Path) -> str:
        return str(path.resolve().relative_to(self._repo_root.resolve()))


def parse_results(output: str) -> list[Finding]:
    findings: list[Finding] = []
    if not output:
        return findings
    for result in json.loads(output):
        for key, severity in (("failures", "deny"), ("warnings", "warn")):
            for item in result.get(key) or []:
                message = str(item["msg"])
                findings.append(Finding(rule=message[:5], message=message, severity=severity))  # type: ignore[arg-type]
    return findings
