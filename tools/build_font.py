#!/usr/bin/env python3
"""Subset the installed, OFL-licensed Noto Japanese face; no downloads."""
from pathlib import Path
from fontTools.ttLib import TTFont
from fontTools import subset

ROOT = Path(__file__).resolve().parents[1]
font = TTFont("/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc", fontNumber=0)
text = "".join(p.read_text() for p in (ROOT / "game").rglob("*") if p.suffix in {".json", ".gd", ".godot"})
text += "".join(chr(x) for x in range(32, 127)) + "−–→←▲△○●℃％…　"
options = subset.Options()
options.name_IDs = ["*"]
options.name_legacy = True
options.name_languages = ["*"]
subsetter = subset.Subsetter(options=options)
subsetter.populate(text=text)
subsetter.subset(font)
target = ROOT / "game/assets/fonts/NotoSansJP-Prototype.ttf"
font.save(target)
license_path = ROOT / "game/assets/fonts/LICENSE-Noto.txt"
license_path.write_text(Path("/usr/share/doc/fonts-noto-cjk/copyright").read_text())
print(f"{target.relative_to(ROOT)}: {target.stat().st_size:,} bytes")
