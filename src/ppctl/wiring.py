"""Composition root: the only module that knows concrete adapter classes.

The CLI gets a `Services` object from here; tests build one from fakes instead (no patching).
"""

from collections.abc import Callable
from dataclasses import dataclass
from pathlib import Path

from pydantic import ValidationError

from ppctl.adapters.clock import SystemClock
from ppctl.adapters.conftest_cli import ConftestCli
from ppctl.adapters.json_inventory import JsonInventory
from ppctl.adapters.request_loader import load_request
from ppctl.adapters.terraform_cli import TerraformCli
from ppctl.adapters.tfjson_workspace import TfJsonWorkspace
from ppctl.adapters.yaml_catalog import YamlCatalog
from ppctl.adapters.yaml_directory import YamlDirectory
from ppctl.config import PpctlSettings, UnknownSettingError
from ppctl.domain.errors import ConfigurationError
from ppctl.domain.request import ProductRequest
from ppctl.services.catalog_service import CatalogService
from ppctl.services.inventory_service import InventoryService
from ppctl.services.provisioning_service import ProvisioningService
from ppctl.services.request_service import RequestService


@dataclass(frozen=True)
class Services:
    catalog: CatalogService
    requests: RequestService
    provisioning: ProvisioningService
    inventory: InventoryService
    load_request: Callable[[Path], ProductRequest]


def load_settings() -> PpctlSettings:
    """Read and validate the `PPCTL_*` configuration (fails fast on unknown variables)."""
    return PpctlSettings.from_environ()


def build_services(settings: PpctlSettings | None = None) -> Services:
    try:
        settings = settings or load_settings()
    except (UnknownSettingError, ValidationError) as error:
        raise ConfigurationError(f"invalid PPCTL_* configuration: {error}") from error
    root = settings.repo_root.resolve()
    catalog = YamlCatalog(root / "products")
    requests = RequestService(catalog, YamlDirectory(root / "platform"))
    inventory = JsonInventory(root / ".ppctl" / "inventory.json")
    provisioning = ProvisioningService(
        requests,
        TfJsonWorkspace(
            build_dir=root / "build" / "stacks",
            state_dir=root / ".ppctl" / "state",
            lock_file=root / "platform" / ".terraform.lock.hcl",
            emulator_endpoint=settings.emulator_endpoint,
        ),
        TerraformCli(settings.terraform_bin, settings.plugin_cache_dir),
        ConftestCli(root, settings.conftest_mode),
        inventory,
        SystemClock(),
        allow_real_aws=settings.allow_real_aws,
    )
    return Services(
        catalog=CatalogService(catalog),
        requests=requests,
        provisioning=provisioning,
        inventory=InventoryService(inventory),
        load_request=load_request,
    )
