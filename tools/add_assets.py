#!/usr/bin/env python3
"""Incrementally upload newly added assets and report only new names/IDs."""
from __future__ import annotations
import json
import subprocess
import sys
from pathlib import Path

ROOT=Path(__file__).resolve().parents[1]
REGISTRY=ROOT/"data"/"roblox_asset_ids.json"
REPORT=ROOT/"data"/"Added_Assets.txt"

def load_registry():
    if not REGISTRY.exists():
        return {}
    try:
        return json.loads(REGISTRY.read_text(encoding="utf-8"))
    except Exception as exc:
        raise SystemExit(f"Cannot read existing asset registry {REGISTRY}: {exc}")

def flatten(data):
    out={}
    for group,entries in (data.get("Textures") or {}).items():
        if isinstance(entries,dict):
            for name,asset_id in entries.items():
                out[f"{group}/{name}"]=str(asset_id)
    for name,asset_id in ((data.get("Models") or {}).get("Nautilus") or {}).items():
        out[f"Models/Nautilus/{name}"]=str(asset_id)
    return out

def main():
    before=flatten(load_registry())
    upload=ROOT/"tools"/"upload_assets.py"
    sync=ROOT/"tools"/"sync_asset_registry.py"

    # upload_assets.py resumes from upload_state.json and content hashes, so existing
    # IDs are reused and only missing/new binary contents are sent to Roblox.
    subprocess.run([sys.executable,str(upload),"--upload"],cwd=ROOT,check=True)
    # No --refresh: preserve the just-updated local registry and moderation state.
    subprocess.run([sys.executable,str(sync)],cwd=ROOT,check=True)

    after=flatten(load_registry())
    added=[(name,asset_id) for name,asset_id in after.items() if before.get(name)!=asset_id]
    added.sort(key=lambda row:row[0].lower())
    REPORT.parent.mkdir(parents=True,exist_ok=True)
    lines=[
        "VERTICAL FRONTIER — NEW ASSETS ADDED",
        "Only keys that were absent or had a different ID before this run.",
        f"New/changed keys: {len(added)}",
        "",
    ]
    lines.extend(f"{name}\t{asset_id}" for name,asset_id in added)
    REPORT.write_text("\n".join(lines)+"\n",encoding="utf-8")
    print(f"Added asset report: {REPORT.relative_to(ROOT)} ({len(added)} keys)")
    return 0

if __name__=="__main__":
    try:
        raise SystemExit(main())
    except subprocess.CalledProcessError as exc:
        print(f"Asset import failed (exit {exc.returncode}). Existing completed IDs remain in upload_state.json.",file=sys.stderr)
        raise SystemExit(exc.returncode or 1)
