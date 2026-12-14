"""Terraform adapter: init, plan to a saved file, show -json, apply that file, read outputs."""

import json
import os
import subprocess
from collections.abc import Mapping
from pathlib import Path

from ppctl.domain.errors import ToolError
from ppctl.domain.plan import PlanResult, summarize


class TerraformCli:
    def __init__(self, binary: str, plugin_cache_dir: Path) -> None:
        self._binary = binary
        self._plugin_cache_dir = plugin_cache_dir

    def plan(self, stack_dir: Path, *, destroy: bool = False) -> PlanResult:
        self._run(stack_dir, "init", "-input=false", "-no-color")
        plan_file, json_file = stack_dir / "tfplan", stack_dir / "plan.json"
        self._run(
            stack_dir, "plan", "-input=false", "-no-color", "-out=tfplan", *(["-destroy"] if destroy else [])
        )
        shown = self._run(stack_dir, "show", "-json", "tfplan")
        json_file.write_text(shown)
        changes = json.loads(shown).get("resource_changes", [])
        summary = summarize(rc["change"]["actions"] for rc in changes if rc.get("mode") == "managed")
        return PlanResult(stack_dir=stack_dir, plan_file=plan_file, json_file=json_file, summary=summary)

    def apply(self, plan: PlanResult) -> Mapping[str, object]:
        self._run(plan.stack_dir, "apply", "-input=false", "-no-color", plan.plan_file.name)
        outputs = json.loads(self._run(plan.stack_dir, "output", "-json"))
        return {name: item["value"] for name, item in outputs.items()}

    def _run(self, stack_dir: Path, *args: str) -> str:
        self._plugin_cache_dir.mkdir(parents=True, exist_ok=True)
        env = {**os.environ, "TF_IN_AUTOMATION": "1", "TF_PLUGIN_CACHE_DIR": str(self._plugin_cache_dir)}
        try:
            proc = subprocess.run(  # noqa: S603 (fixed binary and arguments, no shell)
                [self._binary, f"-chdir={stack_dir}", *args],
                capture_output=True,
                text=True,
                env=env,
                check=False,
            )
        except OSError as error:
            raise ToolError(f"cannot run {self._binary}: {error}") from error
        if proc.returncode != 0:
            tail = "\n".join(proc.stderr.strip().splitlines()[-15:])
            raise ToolError(f"terraform {args[0]} failed in {stack_dir}:\n{tail}")
        return proc.stdout
