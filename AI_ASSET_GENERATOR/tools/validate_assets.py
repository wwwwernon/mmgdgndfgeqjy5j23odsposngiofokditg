#!/usr/bin/env python3
"""Validate the one-GLB / one-unique-PNG asset contract.

Usage:
    python tools/validate_assets.py output

Checks file pairing, unique PNG hashes, manifest consistency, GLB JSON chunk,
one embedded image, one material, and one baseColorTexture reference.
This is a structural preflight, not a replacement for Khronos glTF Validator.
"""
from __future__ import annotations
import hashlib
import json
import struct
import sys
from pathlib import Path

def read_glb(path: Path):
    data = path.read_bytes()
    if len(data) < 20:
        raise ValueError("file too small to be a GLB")
    magic, version, total = struct.unpack_from("<4sII", data, 0)
    if magic != b"glTF" or version != 2 or total != len(data):
        raise ValueError("invalid GLB header/version/length")
    offset = 12
    json_chunk = None
    chunks = []
    while offset < len(data):
        if offset + 8 > len(data):
            raise ValueError("truncated chunk header")
        length, kind = struct.unpack_from("<I4s", data, offset)
        offset += 8
        if offset + length > len(data):
            raise ValueError("truncated chunk")
        payload = data[offset:offset+length]
        offset += length
        chunks.append((kind, payload))
        if kind == b"JSON":
            json_chunk = payload
    if json_chunk is None:
        raise ValueError("missing JSON chunk")
    return json.loads(json_chunk.decode("utf-8").rstrip(" \t\r\n\0")), chunks

def fail(msg):
    print("ERROR:", msg)
    return False

def main(root: Path) -> int:
    models = root / "models"
    textures = root / "textures"
    manifests = root / "manifests"
    errors = 0
    if not models.exists():
        print(f"ERROR: missing {models}")
        return 2
    glbs = sorted(models.rglob("*.glb"))
    if not glbs:
        print("ERROR: no GLB files found")
        return 2
    hashes = {}
    for glb in glbs:
        rel = glb.relative_to(models)
        png = textures / rel.with_suffix(".png")
        manifest = manifests / rel.with_suffix(".json")
        if not png.is_file():
            print(f"ERROR: missing paired PNG: {png}"); errors += 1; continue
        if not manifest.is_file():
            print(f"ERROR: missing manifest: {manifest}"); errors += 1
        digest = hashlib.sha256(png.read_bytes()).hexdigest()
        if digest in hashes:
            print(f"ERROR: texture reused by {glb} and {hashes[digest]}"); errors += 1
        else:
            hashes[digest] = glb
        try:
            doc, chunks = read_glb(glb)
            images = doc.get("images", [])
            materials = doc.get("materials", [])
            textures_glb = doc.get("textures", [])
            if len(images) != 1:
                print(f"ERROR: {glb}: expected exactly 1 embedded image, found {len(images)}"); errors += 1
            elif "bufferView" not in images[0]:
                print(f"ERROR: {glb}: image is not embedded in GLB bufferView"); errors += 1
            if len(materials) != 1:
                print(f"ERROR: {glb}: expected exactly 1 material, found {len(materials)}"); errors += 1
            if len(textures_glb) != 1:
                print(f"ERROR: {glb}: expected exactly 1 glTF texture, found {len(textures_glb)}"); errors += 1
            elif materials:
                pbr = materials[0].get("pbrMetallicRoughness", {})
                if not pbr.get("baseColorTexture"):
                    print(f"ERROR: {glb}: material has no baseColorTexture"); errors += 1
            if manifest.is_file():
                m = json.loads(manifest.read_text(encoding="utf-8"))
                if m.get("asset_id") != glb.stem:
                    print(f"ERROR: {manifest}: asset_id does not match filename"); errors += 1
                if m.get("texture_count") != 1 or m.get("material_count") != 1:
                    print(f"ERROR: {manifest}: material_count/texture_count must both be 1"); errors += 1
                if Path(m.get("model_file", "")).name != glb.name:
                    print(f"ERROR: {manifest}: model_file does not match GLB"); errors += 1
                if Path(m.get("texture_file", "")).name != png.name:
                    print(f"ERROR: {manifest}: texture_file does not match PNG"); errors += 1
        except Exception as exc:
            print(f"ERROR: {glb}: {exc}"); errors += 1
    paired = {p.stem for p in textures.rglob("*.png")} if textures.exists() else set()
    model_ids = {p.stem for p in glbs}
    for extra in sorted(paired - model_ids):
        print(f"WARNING: texture without matching GLB basename: {extra}")
    print(f"Checked {len(glbs)} GLB files; unique PNG hashes: {len(hashes)}; errors: {errors}")
    return 1 if errors else 0

if __name__ == "__main__":
    target = Path(sys.argv[1]) if len(sys.argv) > 1 else Path("output")
    raise SystemExit(main(target))
