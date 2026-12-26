#!/usr/bin/env python3
"""Render Vertical Frontier SVG art to PNG, preserving vector sources."""
from pathlib import Path
import cairosvg
ROOT = Path(__file__).resolve().parent
count = 0
for folder in ("sheets", "backgrounds", "bosses"):
    for src in sorted((ROOT / folder).rglob("*.svg")):
        cairosvg.svg2png(url=str(src), write_to=str(src.with_suffix(".png")))
        count += 1
print(f"Rendered {count} SVG files to PNG.")
