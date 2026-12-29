"""Turns the photographs from `-- --tour` into the map cards. Usage: python tools/make_map_cards.py <folder with auto_map_*.png>"""
import sys
from pathlib import Path
from PIL import Image
src = Path(sys.argv[1]); game = Path(__file__).resolve().parent.parent; host = game.parent / "host-desktop/src/art/maps"
for d in (game / "assets/maps", host): d.mkdir(parents=True, exist_ok=True)
for f in sorted(src.glob("auto_map_*.png")):
    n = f.stem[9:]
    if n.endswith(("_b", "_c")): continue
    im = Image.open(f).convert("RGB").resize((640, 360), Image.LANCZOS); im.save(game / f"assets/maps/{n}.jpg", quality=86); im.save(host / f"{n}.webp", quality=80); print(n)
