#!/usr/bin/env python3
"""Strict offline validator for generated Vertical Frontier GLB + PNG assets."""
from __future__ import annotations
import json
import struct
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MODEL_DIR = ROOT / "Assets" / "Models" / "Nautilus"
MODEL_TEXTURE_DIR = ROOT / "Assets" / "Textures" / "Models"
BLOCK_TEXTURE_DIR = ROOT / "Assets" / "Textures" / "Blocks"
ENTITY_TEXTURE_DIR = ROOT / "Assets" / "Textures" / "Entities"
errors: list[str] = []
warnings: list[str] = []
infos: list[str] = []

def read_png(path: Path) -> tuple[int, int]:
    data = path.read_bytes()
    if len(data) < 24 or data[:8] != b"\x89PNG\r\n\x1a\n":
        raise ValueError("not a PNG")
    width, height = struct.unpack(">II", data[16:24])
    if not width or not height or width > 4096 or height > 4096:
        raise ValueError(f"unsupported dimensions {width}x{height}")
    return width, height

def read_glb(path: Path) -> dict:
    data = path.read_bytes()
    if len(data) < 20:
        raise ValueError("file too small")
    magic, version, declared = struct.unpack_from("<4sII", data, 0)
    if magic != b"glTF" or version != 2 or declared != len(data):
        raise ValueError("invalid GLB 2.0 header or declared length")
    offset = 12
    json_chunk = None
    while offset + 8 <= len(data):
        chunk_length, chunk_type = struct.unpack_from("<II", data, offset)
        offset += 8
        end = offset + chunk_length
        if end > len(data):
            raise ValueError("chunk exceeds file size")
        if chunk_type == 0x4E4F534A:
            json_chunk = data[offset:end].rstrip(b" \t\r\n\x00")
            break
        offset = end
    if json_chunk is None:
        raise ValueError("missing JSON chunk")
    gltf = json.loads(json_chunk.decode("utf-8"))
    if (gltf.get("asset") or {}).get("version") != "2.0":
        raise ValueError("asset.version must be 2.0")
    return gltf

def validate_model(path: Path) -> None:
    try:
        if path.stat().st_size > 20 * 1024 * 1024:
            raise ValueError("exceeds 20 MB import/upload cap")
        gltf = read_glb(path)
        meshes = gltf.get("meshes") or []
        materials = gltf.get("materials") or []
        textures = gltf.get("textures") or []
        images = gltf.get("images") or []
        if len(meshes) != 1:
            raise ValueError(f"expected exactly 1 mesh, found {len(meshes)}")
        primitives = meshes[0].get("primitives") or []
        if len(primitives) != 1:
            raise ValueError(f"expected exactly 1 primitive, found {len(primitives)}")
        if len(materials) != 1:
            raise ValueError(f"expected exactly 1 material, found {len(materials)}")
        if len(textures) != 1 or len(images) != 1:
            raise ValueError(f"expected exactly 1 texture and image, found {len(textures)} textures/{len(images)} images")
        pbr = materials[0].get("pbrMetallicRoughness") or {}
        if not (pbr.get("baseColorTexture") or {}).get("index") == 0:
            raise ValueError("material must reference texture 0 as Base Color")
        image = images[0]
        if "bufferView" not in image and not str(image.get("uri", "")).startswith("data:"):
            raise ValueError("texture must be embedded in the GLB; external image paths are forbidden")
        if gltf.get("skins") or gltf.get("animations"):
            raise ValueError("generated props/mobs must not contain skeletons or animations")
        texture_path = MODEL_TEXTURE_DIR / f"{path.stem}.png"
        if not texture_path.is_file():
            raise ValueError(f"missing paired texture {texture_path.relative_to(ROOT)}")
        width, height = read_png(texture_path)
        if width != height or width not in (256, 512, 1024):
            raise ValueError(f"model texture must be 256/512/1024 square, found {width}x{height}")
        print(f"OK model {path.name} + {texture_path.name}")
    except Exception as exc:
        errors.append(f"{path.relative_to(ROOT)}: {exc}")

def main() -> int:
    MODEL_DIR.mkdir(parents=True, exist_ok=True)
    MODEL_TEXTURE_DIR.mkdir(parents=True, exist_ok=True)
    models = sorted(MODEL_DIR.glob("*.glb"))
    for path in models:
        validate_model(path)

    if BLOCK_TEXTURE_DIR.exists():
        for path in sorted(BLOCK_TEXTURE_DIR.glob("*.png")):
            try:
                width, height = read_png(path)
                if width != height or width not in (16, 32, 64):
                    warnings.append(f"{path.relative_to(ROOT)}: tile should be square 16/32/64, found {width}x{height}")
            except Exception as exc:
                errors.append(f"{path.relative_to(ROOT)}: {exc}")

    if ENTITY_TEXTURE_DIR.exists():
        for path in sorted(ENTITY_TEXTURE_DIR.glob("boss_*.png")):
            try:
                width, height = read_png(path)
                if (width, height) != (1024, 1024):
                    warnings.append(f"{path.relative_to(ROOT)}: boss sprite should be 1024x1024 RGBA, found {width}x{height}")
                data = path.read_bytes()
                # PNG color type 4 or 6 carries alpha; indexed images may also carry tRNS.
                color_type = data[25] if len(data) > 25 else -1
                has_alpha = color_type in (4, 6) or b"tRNS" in data
                if not has_alpha:
                    warnings.append(f"{path.relative_to(ROOT)}: no detectable PNG alpha channel")
            except Exception as exc:
                errors.append(f"{path.relative_to(ROOT)}: {exc}")

    if not models:
        infos.append("No generated GLB files found yet; the validator is ready for the first batch.")
    for item in infos:
        print("INFO:", item)
    for item in warnings:
        print("WARNING:", item)
    for item in errors:
        print("ERROR:", item)
    print(f"Generated asset validation: {len(models)} GLB, {len(warnings)} warnings, {len(errors)} errors")
    return 1 if errors else 0

if __name__ == "__main__":
    raise SystemExit(main())
