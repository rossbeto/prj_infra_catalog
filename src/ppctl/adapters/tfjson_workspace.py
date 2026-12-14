"""Workspace adapter: renders a StackSpec as Terraform JSON in build/stacks/<env>/<team>/<name>/.

Terraform JSON (`main.tf.json`) from plain dicts: deterministic, no template engine, no HCL escaping.
"""

import json
import os
import shutil
from pathlib import Path
from typing import Any

from ppctl.domain.stack import StackSpec

EMULATOR_SERVICES = ("s3", "sns", "kms", "cloudwatch", "sts", "iam")
REQUIRED_VERSION = "~> 1.17"
AWS_PROVIDER = {"source": "hashicorp/aws", "version": "~> 6.75"}
DEPLOY_ROLE = "platform-products-deployer"


def render_stack(
    stack: StackSpec, module_source: str, state_path: str, emulator_endpoint: str
) -> dict[str, Any]:
    env = stack.environment
    module_name = stack.key.name.replace("-", "_")
    provider: dict[str, Any] = {"region": env.region}
    if env.target == "emulator":
        # D-09: on Floci a 12-digit access key is an isolated account: one account per environment.
        provider |= {
            "access_key": env.account_id,
            "secret_key": "test",
            "skip_credentials_validation": True,
            "skip_metadata_api_check": True,
            "s3_use_path_style": True,
            "max_retries": 2,  # an emulator that is down fails in seconds, not after ~70 s of retries
            "endpoints": {service: emulator_endpoint for service in EMULATOR_SERVICES},
        }
    else:
        provider |= {
            "allowed_account_ids": [env.account_id],
            "assume_role": {"role_arn": f"arn:aws:iam::{env.account_id}:role/{DEPLOY_ROLE}"},
        }
    inputs = {k: v for k, v in stack.module_inputs.items() if v is not None}
    return {
        "terraform": {
            "required_version": REQUIRED_VERSION,
            "required_providers": {"aws": AWS_PROVIDER},
            "backend": {"local": {"path": state_path}},
        },
        "provider": {"aws": provider},
        "module": {module_name: {"source": module_source, **inputs}},
        "output": {name: {"value": f"${{module.{module_name}.{name}}}"} for name in stack.product.outputs},
    }


class TfJsonWorkspace:
    def __init__(self, build_dir: Path, state_dir: Path, lock_file: Path, emulator_endpoint: str) -> None:
        self._build_dir = build_dir
        self._state_dir = state_dir
        self._lock_file = lock_file
        self._emulator_endpoint = emulator_endpoint

    def write(self, stack: StackSpec) -> Path:
        key = stack.key
        stack_dir = self._build_dir / key.environment / key.team / key.name
        stack_dir.mkdir(parents=True, exist_ok=True)
        state_file = self._state_dir / key.environment / key.team / f"{key.name}.tfstate"
        state_file.parent.mkdir(parents=True, exist_ok=True)
        # A committed lock file: init takes ~3 s instead of ~100 s (changes/0002 #12).
        shutil.copyfile(self._lock_file, stack_dir / ".terraform.lock.hcl")
        document = render_stack(
            stack,
            module_source=os.path.relpath(stack.product.module_dir, stack_dir),
            state_path=os.path.relpath(state_file, stack_dir),
            emulator_endpoint=self._emulator_endpoint,
        )
        (stack_dir / "main.tf.json").write_text(json.dumps(document, indent=2, sort_keys=True) + "\n")
        return stack_dir
