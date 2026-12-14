"""Browse the product catalog."""

from ppctl.domain.catalog import Product, versions_of
from ppctl.ports import Catalog


class CatalogService:
    def __init__(self, catalog: Catalog) -> None:
        self._catalog = catalog

    def list(self) -> list[Product]:
        return sorted(self._catalog.products(), key=lambda p: (p.name, p.version))

    def show(self, name: str) -> Product:
        """The newest version of a product."""
        return max(versions_of(self._catalog.products(), name), key=lambda p: p.version)
