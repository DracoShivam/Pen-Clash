"""Read-only view of catalog.json, which tools/export_catalog.py generates from res://data."""

from __future__ import annotations

import json
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any

from app.errors import ApiError


@dataclass(frozen=True)
class Catalog:
    raw: dict[str, Any]
    version: str
    items: dict[str, dict[str, Any]]
    products: dict[str, dict[str, Any]]
    rewards: dict[str, int]
    kinds: dict[str, str] = field(default_factory=dict)

    @classmethod
    def load(cls, path: Path) -> Catalog:
        if not path.exists():
            raise RuntimeError(f"{path} is missing. Run: ./run.sh catalog")
        raw = json.loads(path.read_text(encoding="utf-8"))
        items: dict[str, dict[str, Any]] = {}
        kinds: dict[str, str] = {}
        for kind in ("pens", "skins", "arenas", "cosmetics"):
            for item in raw.get(kind, []):
                items[item["id"]] = item
                kinds[item["id"]] = kind
        products = {product["id"]: product for product in raw["products"]}
        return cls(raw, raw["version"], items, products, raw["rewards"], kinds)

    @property
    def free_item_ids(self) -> list[str]:
        return [item_id for item_id, item in self.items.items() if item["unlocked_by_default"]]

    def item(self, item_id: str) -> dict[str, Any]:
        if item_id not in self.items:
            raise ApiError(404, "unknown_item", f"No item '{item_id}' in the catalog")
        return self.items[item_id]

    def product(self, product_id: str) -> dict[str, Any]:
        if product_id not in self.products:
            raise ApiError(404, "unknown_product", f"No product '{product_id}' in the catalog")
        return self.products[product_id]
