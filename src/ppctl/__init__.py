"""ppctl: the self-service engine for AWS platform products.

Layers: cli -> services -> domain/ports <- adapters; wiring is the composition root.
"""

from importlib.metadata import version

__version__ = version("ppctl")
