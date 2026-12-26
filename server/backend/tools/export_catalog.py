#!/usr/bin/env python3
"""Generates catalog.json (what the backend sells) from the game's own data files.

    python tools/export_catalog.py [--project <godot project>] [--out catalog.json]

Reads res://data/{pens,skins,arenas,cosmetics,store}/*.tres and data/rules/default_rules.tres as
text. Godot leaves out fields that equal the script default, so defaults are read from
the matching script. Standard library only. Exits 1 when the data is not sellable
(missing or duplicate ids, negative prices).
"""

from __future__ import annotations

import argparse
import hashlib
import json
import re
import sys
from pathlib import Path
from typing import Any

BACKEND_ROOT = Path(__file__).resolve().parents[1]
PROJECT_ROOT = BACKEND_ROOT.parents[1]

DEFS = "game/core/defs"
RARITIES = ("Common", "Rare", "Epic", "Legendary")
# Catalog field -> value used when neither the file nor the script has it (arenas).
ITEM_FIELDS: dict[str, Any] = {
    "id": "",
    "display_name": "",
    "price_coins": 0,
    "price_gems": 0,
    "unlocked_by_default": True,
    "rarity": 0,
}
ITEM_KINDS = {"pens": "pen_def.gd", "skins": "skin_def.gd", "arenas": "arena_def.gd", "cosmetics": "cosmetic_def.gd"}
# Order of CosmeticDef.Slot in the game.
COSMETIC_SLOTS = ("trail", "hit_effect", "idle_animation", "ring_out_effect", "victory_pose")
PRODUCT_FIELDS: dict[str, Any] = {
    "id": "",
    "title": "",
    "grants_coins": 0,
    "grants_gems": 0,
    "grants_item_ids": [],
}
REWARD_FIELDS: dict[str, Any] = {"coins_win": 50, "coins_loss": 15, "coins_per_ring_out": 10}

PROPERTY_START = re.compile(r"^(\w+) = ", re.MULTILINE)
SCRIPT_DEFAULT = re.compile(r"^@export.*?\bvar (\w+)\s*(?::\s*[\w\[\]]+)?\s*:?=\s*(.+?)\s*$", re.M)
STRING = re.compile(r'"((?:[^"\\]|\\.)*)"', re.DOTALL)
TYPED_ARRAY = re.compile(r"^Array\[\w+\]\((.*)\)$", re.DOTALL)


class CatalogError(Exception):
    pass


def parse_value(text: str) -> Any:
    """Numbers, bools, strings, StringNames and string arrays; None for anything else."""
    text = text.strip()
    typed = TYPED_ARRAY.match(text)
    if typed:
        text = typed.group(1).strip()
    if text.startswith("["):
        return [_unescape(match) for match in STRING.findall(text)]
    string = STRING.fullmatch(text.removeprefix("&"))
    if string:
        return _unescape(string.group(1))
    if text in ("true", "false"):
        return text == "true"
    for number in (int, float):
        try:
            return number(text)
        except ValueError:
            continue
    return None


def _unescape(text: str) -> str:
    return re.sub(r"\\(.)", lambda m: {"n": "\n", "t": "\t"}.get(m.group(1), m.group(1)), text)


def parse_tres(text: str) -> dict[str, Any]:
    """Properties of the main [resource] section."""
    _, marker, body = text.partition("\n[resource]")
    if not marker:
        raise CatalogError("no [resource] section")
    # Blank out strings first, so text inside a description can never look like a property.
    masked = STRING.sub(lambda m: '"' + "\0" * (len(m.group(0)) - 2) + '"', body)
    starts = list(PROPERTY_START.finditer(masked))
    ends = [match.start() for match in starts[1:]] + [len(body)]
    return {
        match.group(1): parse_value(body[match.end() : end])
        for match, end in zip(starts, ends, strict=True)
    }


def script_defaults(path: Path) -> dict[str, Any]:
    if not path.exists():
        return {}
    found = SCRIPT_DEFAULT.findall(path.read_text(encoding="utf-8"))
    return {name: parse_value(value) for name, value in found}


def read_resource(path: Path, defaults: dict[str, Any], fields: dict[str, Any]) -> dict[str, Any]:
    try:
        values = parse_tres(path.read_text(encoding="utf-8")) if path.exists() else {}
    except CatalogError as error:
        raise CatalogError(f"{path}: {error}") from error
    out = {}
    for name, fallback in fields.items():
        value = values.get(name, defaults.get(name))
        out[name] = fallback if value is None else value
        if type(out[name]) is not type(fallback):
            raise CatalogError(f"{path}: {name} has unexpected value {value!r}")
        if isinstance(out[name], int) and out[name] < 0:
            raise CatalogError(f"{path}: {name} must not be negative")
    return out


def read_folder(folder: Path, script: Path, fields: dict[str, Any]) -> list[dict[str, Any]]:
    defaults = script_defaults(script)
    rows = []
    for path in sorted(folder.glob("*.tres")):
        row = read_resource(path, defaults, fields)
        if not row["id"]:
            raise CatalogError(f"{path}: id is empty")
        rows.append(row)
    return rows


def build_catalog(project: Path) -> dict[str, Any]:
    data = project / "data"
    catalog: dict[str, Any] = {}
    for kind, script in ITEM_KINDS.items():
        fields = ITEM_FIELDS | ({"slot": 0} if kind == "cosmetics" else {})
        catalog[kind] = read_folder(data / kind, project / DEFS / script, fields)
        for item in catalog[kind]:
            item["rarity"] = RARITIES[item["rarity"]]
            if "slot" in item:
                item["slot"] = COSMETIC_SLOTS[item["slot"]]
    catalog["products"] = read_folder(
        data / "store", project / "game/meta/product_def.gd", PRODUCT_FIELDS
    )
    catalog["rewards"] = read_resource(
        data / "rules/default_rules.tres",
        script_defaults(project / DEFS / "match_rules.gd"),
        REWARD_FIELDS,
    )
    _require_unique_ids(catalog)
    canonical = json.dumps(catalog, sort_keys=True, separators=(",", ":"))
    return {"version": hashlib.sha256(canonical.encode()).hexdigest()[:16], **catalog}


def _require_unique_ids(catalog: dict[str, Any]) -> None:
    """Saves and inventories use one flat id space for everything sold."""
    seen: dict[str, str] = {}
    for kind in ITEM_KINDS:
        for item in catalog[kind]:
            if item["id"] in seen:
                raise CatalogError(f"id '{item['id']}' is used in {seen[item['id']]} and {kind}")
            seen[item["id"]] = kind


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--project", type=Path, default=PROJECT_ROOT)
    parser.add_argument("--out", type=Path, default=BACKEND_ROOT / "catalog.json")
    options = parser.parse_args()
    try:
        catalog = build_catalog(options.project)
    except CatalogError as error:
        print(f"catalog export failed: {error}", file=sys.stderr)
        return 1
    options.out.write_text(json.dumps(catalog, indent=2, ensure_ascii=False) + "\n", "utf-8")
    counts = ", ".join(f"{len(catalog[kind])} {kind}" for kind in (*ITEM_KINDS, "products"))
    print(f"{options.out}: {counts}, version {catalog['version']}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
