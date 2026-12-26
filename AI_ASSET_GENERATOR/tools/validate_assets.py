#!/usr/bin/env python3
"""Validate the one-GLB / one-unique-PNG asset contract.

Usage: python tools/validate_assets.py output

Checks paired files, unique texture hashes, manifests, and that each GLB
contains exactly one embedded PNG image which byte-matches its external PNG.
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
    doc = None
    bin_chunk = None
    while offset < len(data):
        if offset + 8 > len(data):
            raise ValueError("truncated chunk header")
        length, kind = struct.unpack_from("<I4s", data, offset)
        offset += 8
        if offset + length > len(data):
            raise ValueError("truncated chunk")
        payload = data[offset:offset + length]
        offset += length
        if kind == b"JSON":
            doc = json.loads(payload.decode("utf-8").rstrip(" \t\r\n\0"))
        elif kind == b"BIN" + bytes([0]):
            bin_chunk = payload
    if doc is None:
        raise ValueError("missing JSON chunk")
    return doc, bin_chunk

def embedded_image(doc, binary):
    images = doc.get("images", [])
    if len(images) != 1:
        raise ValueError(f"expected exactly 1 image, found {len(images)}")
    image = images[0]
    if "bufferView" not in image:
        raise ValueError("image is not embedded through bufferView")
    if image.get("mimeType") != "image/png":
        raise ValueError(f"embedded image must be PNG, got {image.get('mimeType')}")
    if binary is None:
        raise ValueError("missing GLB BIN chunk")
    views = doc.get("bufferViews", [])
    index = image["bufferView"]
    if index < 0 or index >= len(views):
        raise ValueError("image bufferView index is invalid")
    view = views[index]
    start = int(view.get("byteOffset", 0))
    end = start + int(view["byteLength"])
    if start < 0 or end > len(binary):
        raise ValueError("image bufferView exceeds BIN chunk")
    return binary[start:end]

def main(root: Path) -> int:
    models, textures, manifests = root / "models", root / "textures", root / "manifests"
    if not models.exists():
        print(f"ERROR: missing {models}")
        return 2
    glbs = sorted(models.rglob("*.glb"))
    if not glbs:
        print("ERROR: no GLB files found")
        return 2
    errors, hashes = 0, {}
    model_ids = set()
    for glb in glbs:
        rel = glb.relative_to(models)
        model_ids.add(glb.stem)
        png = textures / rel.with_suffix(".png")
        manifest = manifests / rel.with_suffix(".json")
        if not png.is_file():
            print(f"ERROR: missing paired PNG: {png}"); errors += 1; continue
        if not manifest.is_file():
            print(f"ERROR: missing manifest: {manifest}"); errors += 1
        png_bytes = png.read_bytes()
        digest = hashlib.sha256(png_bytes).hexdigest()
        if digest in hashes:
            print(f"ERROR: texture reused by {glb} and {hashes[digest]}"); errors += 1
        else:
            hashes[digest] = glb
        try:
            doc, binary = read_glb(glb)
            materials = doc.get("materials", [])
            textures_glb = doc.get("textures", [])
            if len(materials) != 1:
                print(f"ERROR: {glb}: expected exactly 1 material, found {len(materials)}"); errors += 1
            if len(textures_glb) != 1:
                print(f"ERROR: {glb}: expected exactly 1 glTF texture, found {len(textures_glb)}"); errors += 1
            if materials:
                pbr = materials[0].get("pbrMetallicRoughness", {})
                tex = pbr.get("baseColorTexture")
                if not tex:
                    print(f"ERROR: {glb}: material has no baseColorTexture"); errors += 1
                elif tex.get("index") != 0:
                    print(f"ERROR: {glb}: baseColorTexture must reference the sole texture index 0"); errors += 1
            embedded = embedded_image(doc, binary)
            if hashlib.sha256(embedded).digest() != hashlib.sha256(png_bytes).digest():
                print(f"ERROR: {glb}: embedded PNG differs from paired external PNG"); errors += 1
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
    for extra in sorted(p.stem for p in textures.rglob("*.png") if p.stem not in model_ids):
        print(f"WARNING: texture without matching GLB basename: {extra}")
    print(f"Checked {len(glbs)} GLB files; unique PNG hashes: {len(hashes)}; errors: {errors}")
    return 1 if errors else 0

if __name__ == "__main__":
    target = Path(sys.argv[1]) if len(sys.argv) > 1 else Path("output")
    raise SystemExit(main(target))
