import json
import subprocess
import sys
from pathlib import Path

import pytest

from app.config import BACKEND_ROOT, PROJECT_ROOT
from app.services.catalog import Catalog

SCRIPT = BACKEND_ROOT / "tools" / "export_catalog.py"

PEN_SCRIPT = """class_name PenDef
@export var id: StringName = &""
@export var display_name: String = "Pen"
@export_range(0.6, 2.5, 0.05) var length: float = 1.5
@export var unlocked_by_default: bool = true
@export var price_coins: int = 7
@export_enum("Common", "Rare", "Epic", "Legendary") var rarity: int = 1
"""

PEN = """[gd_resource type="Resource" script_class="PenDef" format=3]

[sub_resource type="Resource" id="x"]
price_coins = 111

[resource]
script = ExtResource("1")
id = &"%s"
display_name = "The \\"Big\\" One"
description = "Tricky:
price_coins = 999
[resource]"
length = 1.4
unlocked_by_default = false
%s
"""


def write(path: Path, text: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text)


def export(project: Path) -> subprocess.CompletedProcess[str]:
    command = [sys.executable, SCRIPT, "--project", project, "--out", project / "catalog.json"]
    return subprocess.run(command, capture_output=True, text=True, check=False)


@pytest.fixture
def project(tmp_path: Path) -> Path:
    write(tmp_path / "game/core/defs/pen_def.gd", PEN_SCRIPT)
    write(tmp_path / "data/pens/a.tres", PEN % ("a", "price_coins = 250\nrarity = 3"))
    return tmp_path


def test_reads_values_defaults_and_tricky_strings(project):
    write(project / "data/pens/b.tres", PEN % ("b", ""))
    write(
        project / "data/store/pack.tres",
        '[gd_resource]\n\n[resource]\nid = &"pack"\ntitle = "PACK"\ngrants_coins = 5\n'
        'grants_item_ids = Array[StringName]([&"a", &"remove_ads"])\n',
    )
    result = export(project)
    assert result.returncode == 0, result.stderr
    catalog = json.loads((project / "catalog.json").read_text())
    assert catalog["pens"][0] == {
        "id": "a", "display_name": 'The "Big" One', "price_coins": 250, "price_gems": 0,
        "unlocked_by_default": False, "rarity": "Legendary",
    }  # fmt: skip
    assert (catalog["pens"][1]["price_coins"], catalog["pens"][1]["rarity"]) == (7, "Rare")
    assert catalog["products"][0]["grants_item_ids"] == ["a", "remove_ads"]
    assert catalog["skins"] == catalog["arenas"] == catalog["cosmetics"] == []  # missing folders are fine
    assert catalog["rewards"] == {"coins_win": 50, "coins_loss": 15, "coins_per_ring_out": 10}


def test_cosmetics_carry_their_slot(project):
    item = '[gd_resource]\n\n[resource]\nid = &"hearts"\nslot = 1\nprice_coins = 300\n'
    write(project / "data/cosmetics/hearts.tres", item)
    assert export(project).returncode == 0
    path = project / "catalog.json"
    assert json.loads(path.read_text())["cosmetics"][0]["slot"] == "hit_effect"
    assert Catalog.load(path).item("hearts")["price_coins"] == 300


def test_version_follows_the_content(project):
    def version() -> str:
        assert export(project).returncode == 0
        return Catalog.load(project / "catalog.json").version

    first = version()
    assert version() == first
    write(project / "data/pens/a.tres", PEN % ("a", "price_coins = 251"))
    assert version() != first


@pytest.mark.parametrize(
    ("path", "content", "message"),
    [
        ("data/pens/b.tres", PEN % ("a", ""), "id 'a' is used in pens and pens"),
        ("data/skins/s.tres", PEN % ("a", ""), "id 'a' is used in pens and skins"),
        ("data/pens/b.tres", PEN % ("", ""), "id is empty"),
        ("data/pens/b.tres", PEN % ("b", "price_coins = -5"), "must not be negative"),
        ("data/pens/b.tres", "half written", "no [resource] section"),
    ],
)
def test_unsellable_data_is_refused(project, path, content, message):
    write(project / path, content)
    result = export(project)
    assert result.returncode == 1 and message in result.stderr


def test_real_game_data_exports(tmp_path):
    """Skipped in a container build, where only the backend folder exists."""
    if not (PROJECT_ROOT / "project.godot").exists():
        pytest.skip("not inside the game repository")
    out = tmp_path / "catalog.json"
    subprocess.run([sys.executable, SCRIPT, "--out", out], check=True, capture_output=True)
    catalog = Catalog.load(out)
    assert set(catalog.rewards) == {"coins_win", "coins_loss", "coins_per_ring_out"}
    for product in catalog.products.values():
        assert product["grants_coins"] or product["grants_gems"] or product["grants_item_ids"]
