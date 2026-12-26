#!/usr/bin/env python3
"""Build a moderation-aware asset registry from the public upload JSON files.

Downloads the exact JSON files from the user's GitHub repository when missing,
then writes UploadedAssetIds.lua, AssetRegistry.lua, CSV/JSON audit and
WorldAssetPools.lua. Only Approved assets are emitted as runtime IDs.
"""
from __future__ import annotations
import csv, json, re, sys, urllib.request
from pathlib import Path
from collections import Counter, defaultdict

ROOT = Path(__file__).resolve().parents[1]
DATA = ROOT / "data"
SHARED = ROOT / "src" / "shared"
URLS = {
    "roblox_asset_ids.json": "https://raw.githubusercontent.com/wwwwernon/mmgdgndfgeqjy5j23odsposngiofokditg/main/roblox_asset_ids.json",
    "upload_state.json": "https://raw.githubusercontent.com/wwwwernon/mmgdgndfgeqjy5j23odsposngiofokditg/main/upload_state.json",
}


FORCE_REFRESH = "--refresh" in sys.argv[1:]


def obtain(name: str) -> dict:
    path = DATA / name
    if FORCE_REFRESH or not path.exists():
        DATA.mkdir(parents=True, exist_ok=True)
        print(f"Downloading {name} from the configured public GitHub repository...")
        req = urllib.request.Request(URLS[name], headers={"User-Agent": "VerticalFrontier-AssetRegistry/1.0"})
        try:
            with urllib.request.urlopen(req, timeout=45) as response:
                payload = response.read()
            # Validate before replacing a known-good cached copy.
            json.loads(payload.decode("utf-8"))
            path.write_bytes(payload)
        except Exception as exc:
            if path.exists():
                print(f"WARNING: refresh failed ({exc}); using cached {name}")
            else:
                raise RuntimeError(f"Cannot download {name}: {exc}. Place the JSON in {DATA} and rerun.") from exc
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except Exception as exc:
        raise RuntimeError(f"Invalid JSON in {path}: {exc}") from exc


def numeric_id(value):
    if value is None:
        return None
    if isinstance(value, int):
        return str(value)
    s = str(value).strip()
    s = s.replace("rbxassetid://", "").strip()
    return s if s.isdigit() and s != "0" else None


def lua_quote(value: str) -> str:
    return '"' + value.replace('\\', '\\\\').replace('"', '\\"').replace('\n', '\\n') + '"'


def classify(group: str, name: str, kind: str):
    n = name.lower().replace(" ", "_")
    if kind == "Model":
        if n.endswith("_door"): return ("WorldModel", "Door", "dungeon/settlement", "doorway; choose wood/metal variant by biome or structure")
        if n.endswith("_trapdoor"): return ("WorldModel", "Hatch", "caves/dungeon", "floor hatches, vertical shafts and dungeon access")
        if n.endswith("_fence") or n in {"iron_bars", "nether_brick_fence"}: return ("WorldModel", "Barrier", "surface/dungeon", "railings, bridges, cages and room dividers")
        if "leaves" in n: return ("WorldModel", "Canopy", "forest/biome-specific", "tree crowns; pair with matching trunk family")
        if "ore" in n: return ("WorldModel", "OreNode", "underground/depth-tier", "ore-bearing tile; place only in allowed depth band")
        if any(k in n for k in ("coral", "seagrass", "kelp", "sea_pickle", "lily_pad")): return ("WorldModel", "AquaticPlant", "underwater/wetland", "underwater seabed or water surface")
        if any(k in n for k in ("vine", "roots", "dripleaf", "dripstone", "lichen", "spore_blossom")): return ("WorldModel", "CavePlant", "caves/wetlands", "ceiling, wall or cave floor decoration")
        if any(k in n for k in ("mushroom", "fungus", "cactus", "grass", "flower", "sapling", "bush", "beetroots", "carrots", "potatoes", "wheat", "fern", "azalea")): return ("WorldModel", "SurfaceFlora", "biome-specific", "plant on suitable biome surface or crop plot")
        if any(k in n for k in ("table", "bookshelf", "lectern", "furnace", "barrel", "jukebox", "bell", "lodestone", "spawner", "vault", "lantern", "beehive", "bee_nest", "anvil", "stonecutter", "campfire", "cauldron", "brewing_stand")): return ("WorldModel", "Furniture", "dungeon/camp/poi", "interior furnishing or station")
        if "rail" in n or n in {"dispenser", "dropper", "comparator", "target", "note_block", "respawn_anchor", "piston", "observer"}: return ("WorldModel", "Mechanism", "dungeon/poi", "trap, mechanism or interactive prop")
        return ("WorldModel", "Prop", "poi/biome-specific", "contextual decorative prop; never random terrain")

    if group == "Blocks":
        if "_ore" in n: return ("WorldTexture", "OreTexture", "underground/depth-tier", "ore-bearing tile")
        if any(k in n for k in ("_door", "_trapdoor", "_fence", "iron_bars", "chain", "ladder")): return ("WorldTexture", "StructureTexture", "dungeon/settlement", "doors, hatches, fences, grilles and ladders")
        if any(k in n for k in ("leaves", "_log", "_planks", "sapling", "bamboo", "stem")): return ("WorldTexture", "TreeTexture", "forest/biome-specific", "matching tree family: trunk, top, leaves and planks")
        if any(k in n for k in ("coral", "seagrass", "kelp", "sea_pickle", "lily_pad")): return ("WorldTexture", "AquaticTexture", "underwater/wetland", "aquatic flora, coral or water decoration")
        if any(k in n for k in ("vine", "roots", "dripleaf", "dripstone", "lichen", "spore_blossom", "pointed_dripstone")): return ("WorldTexture", "CaveFloraTexture", "caves/wetlands", "hanging or cave decoration")
        if any(k in n for k in ("flower", "tulip", "allium", "dandelion", "poppy", "orchid", "bluet", "cornflower", "daisy", "rose", "petals", "fern", "grass", "bush", "mushroom", "fungus", "cactus", "beetroots", "carrots", "potatoes", "wheat", "crop")): return ("WorldTexture", "SurfaceFloraTexture", "surface/biome-specific", "flower, crop or surface plant")
        if any(k in n for k in ("water", "lava", "ice", "snow", "sand", "dirt", "stone", "deepslate", "basalt", "tuff", "calcite", "clay", "gravel", "mud", "netherrack", "blackstone", "bedrock", "obsidian", "magma")): return ("WorldTexture", "TerrainTexture", "world strata", "terrain tile face / material")
        if any(k in n for k in ("furnace", "crafting_table", "cartography", "lectern", "bookshelf", "barrel", "anvil", "bell", "campfire", "lantern", "jukebox", "smithing_table", "stonecutter", "beehive", "bee_nest", "cauldron", "brewing_stand", "spawner", "vault", "chest", "beacon")): return ("WorldTexture", "FurnitureTexture", "dungeon/camp/poi", "station or interior prop face")
        return ("WorldTexture", "BuildingTexture", "construction/poi", "building material or decorative block; use in structures")

    if group == "Items":
        if any(k in n for k in ("apple", "bread", "beef", "chicken", "porkchop", "mutton", "rabbit", "salmon", "cod", "potato", "carrot", "berries", "cookie", "cake", "pie", "stew", "melon_slice", "glow_berries", "honey_bottle", "kelp")): return ("InventoryImage", "Food", "inventory/loot", "food icon; usable only when a matching game consumable exists")
        if any(k in n for k in ("pickaxe", "axe", "hoe", "shovel", "sword", "bow", "crossbow", "trident", "fishing_rod", "shears", "brush")): return ("InventoryImage", "ToolWeapon", "inventory/equipment", "tool or weapon icon")
        if any(k in n for k in ("helmet", "chestplate", "leggings", "boots", "elytra", "armor", "shield")): return ("InventoryImage", "Equipment", "inventory/equipment", "equipment icon")
        if any(k in n for k in ("boat", "raft", "minecart", "saddle")): return ("InventoryImage", "Transport", "inventory/utility", "transport or traversal icon")
        return ("InventoryImage", "MaterialOrUtility", "inventory/loot/crafting", "resource, crafting ingredient or utility")

    if group == "ItemIcons": return ("InventoryImage", "GameItemIcon", "inventory/hotbar", "icon for a game item; map to internal item ID")
    if group == "UI": return ("InterfaceImage", "UI", "interface", "interface panel, widget, bitmap font or menu texture")
    if group == "Particles": return ("EffectImage", "Particle", "combat/mining/environment", "particle or impact animation frame")
    if group == "Entities": return ("EntityImage", "EnemySprite", "enemy/boss visuals", "enemy or creature sprite")
    return ("OtherImage", "Other", "manual review", "unclassified")


def read_lua_text(path: Path) -> str:
    return path.read_text(encoding="utf-8") if path.exists() else ""


def parse_block_catalog(path: Path):
    """Read the project's one-line def(...) declarations without requiring a Luau runtime."""
    text = read_lua_text(path)
    blocks = []
    pattern = re.compile(r'^\s*(\w+)\s*=\s*def\("([^"]+)",\s*(?:"([^"]+)"|(nil))\s*,(.*)$')
    for line in text.splitlines():
        match = pattern.match(line)
        if not match:
            continue
        block_id, display_name, texture, _nil, tail = match.groups()
        model_match = re.search(r'AssetModel\s*=\s*"([^"]+)"', tail)
        blocks.append({
            "BlockId": block_id,
            "DisplayName": display_name,
            "TextureKey": texture or "",
            "ModelKey": model_match.group(1) if model_match else "",
            "Door": "Door=true" in tail,
            "Sprite": "Sprite=true" in tail,
            "Solid": "Solid=false" not in tail,
        })
    return blocks


def placement_for_block(block_id: str, texture_key: str):
    n = (block_id + " " + texture_key).lower()
    if "ore" in n or "crystal" in n: return ("Underground", "strata/depth band; ore vein or crystal pocket")
    if "door" in n or "trapdoor" in n: return ("Structures", "doorway/hatch; must align to a two-cell opening")
    if any(k in n for k in ("coral", "seagrass", "kelp", "pickle", "lily_pad")): return ("Aquatic", "underwater seabed or wetland waterline")
    if any(k in n for k in ("vine", "root", "lichen", "dripstone", "dripleaf", "spore")): return ("Caves", "ceiling, wall or supported cave floor only")
    if any(k in n for k in ("leaves", "log", "sapling", "tree", "wood")): return ("ForestBiome", "match tree family to current biome; canopy above trunk")
    if any(k in n for k in ("flower", "grass", "bush", "mushroom", "fungus", "cactus", "wheat", "carrot", "potato", "beetroot")): return ("SurfaceFlora", "biome-specific surface or cultivated plot")
    if any(k in n for k in ("furnace", "table", "bookshelf", "barrel", "vault", "spawner", "lantern", "bars", "fence", "ladder", "bell")): return ("POI/Dungeon", "camp, room, dungeon or constructed structure")
    return ("Terrain/Building", "solid tile, wall or intentionally constructed prop")


def snake_item(item_id: str) -> str:
    aliases = {
        "WoodenPick":"wooden_pickaxe", "CopperPick":"copper_pickaxe", "IronPick":"iron_pickaxe",
        "CinderPick":"golden_pickaxe", "HollowPick":"netherite_pickaxe",
        "WoodenBlade":"wooden_sword", "CopperBlade":"copper_ingot", "IronBlade":"iron_sword",
        "AerieLance":"trident", "GrappleRig":"tripwire_hook", "FeatherGlider":"elytra", "AetherWings":"elytra",
        "WindBoots":"leather_boots", "WovenVest":"leather_chestplate", "RootscaleCoat":"chainmail_chestplate",
        "AerieMail":"diamond_chestplate", "CopperOre":"copper_ingot", "IronOre":"raw_iron", "GoldOre":"raw_gold",
        "Coal":"coal", "CopperIngot":"copper_ingot", "IronIngot":"iron_ingot", "GoldIngot":"gold_ingot",
        "CinderShard":"blaze_powder", "HollowCrystal":"amethyst_shard", "AncientShard":"echo_shard",
        "TempleFragment":"prismarine_shard", "Cloudstone":"calcite", "SkyBloom":"allium", "CanopyFiber":"string",
        "RootBark":"oak_log", "Wood":"stick", "Fiber":"string", "SlimeGel":"slime_ball", "DirtBlock":"dirt",
        "StoneBlock":"stone", "SandBlock":"sand", "SandstoneBlock":"sandstone", "SnowBlock":"snowball",
        "IceBlock":"ice", "WoodBlock":"oak_planks", "MossBlock":"moss_block", "ClayBlock":"clay_ball",
        "AncientBlock":"gilded_blackstone", "ObsidianBlock":"obsidian", "Skyglass":"glass", "Torch":"torch",
        "Apple":"apple", "Bread":"bread", "CookedBeef":"cooked_beef", "SweetBerries":"sweet_berries",
        "GlowBerries":"glow_berries", "CakeSlice":"cake", "Carrot":"carrot", "BakedPotato":"baked_potato", "Wheat":"wheat",
    }
    if item_id in aliases: return aliases[item_id]
    return re.sub(r"(?<!^)([A-Z])", r"_\1", item_id).lower()


def build_gameplay_maps(ids: dict, rows: list[dict], status_by_id: dict, failed: dict):
    by_group = {}
    for row in rows:
        by_group.setdefault(row["Group"], {})[row["Key"]] = row
    texture_rows = by_group.get("Blocks", {})
    model_rows = by_group.get("Nautilus", {})
    worldgen_text = read_lua_text(ROOT / "src/server/Main/Services/WorldGenerator.lua")

    block_rows = []
    for block in parse_block_catalog(ROOT / "src/shared/BlockCatalog.lua"):
        texture = texture_rows.get(block["TextureKey"], {}) if block["TextureKey"] else {}
        # AssetResolver can infer a Nautilus override from the block texture key
        # when AssetModel is not explicitly set in BlockCatalog.
        model_key = block["ModelKey"] or (block["TextureKey"] if block["TextureKey"] in model_rows else "")
        model = model_rows.get(model_key, {}) if model_key else {}
        texture_status = texture.get("Status", "NoTexture")
        model_status = model.get("Status", "NoModel")
        if model_key and not model:
            failed_names = {Path(k.replace("\\", "/")).stem for k in failed}
            model_status = "UploadFailed" if model_key in failed_names else "NotInUploadedModelMap"
        if model_status == "Approved":
            visual_mode = "NautilusModel"
        elif texture_status == "Approved":
            visual_mode = "FaithfulSprite" if block["Sprite"] or not block["Solid"] else ("FaithfulDoorPanel" if block["Door"] else "FaithfulTexturedCube")
        else:
            visual_mode = "ProceduralColorFallback"
        # Only state that a block is generated when its identifier is referenced by the actual world generator.
        referenced = bool(re.search(r"\b" + re.escape(block["BlockId"]) + r"\b", worldgen_text))
        system, rule = placement_for_block(block["BlockId"], block["TextureKey"])
        block_rows.append({
            **{**block, "ModelKey": model_key},
            "TextureAssetId": texture.get("AssetId", ""),
            "TextureStatus": texture_status,
            "ModelAssetId": model.get("AssetId", ""),
            "ModelStatus": model_status,
            "VisualMode": visual_mode,
            "WorldGeneratorReference": "Yes" if referenced else "No",
            "GameplaySystem": system,
            "PlacementRule": rule,
        })

    def write_csv(path: Path, data: list[dict]):
        if not data:
            path.write_text("", encoding="utf-8")
            return
        with path.open("w", newline="", encoding="utf-8-sig") as f:
            writer = csv.DictWriter(f, fieldnames=list(data[0].keys()))
            writer.writeheader()
            writer.writerows(data)

    write_csv(DATA / "Block_Generation_Map.csv", block_rows)

    # ItemCatalog is the authoritative list of implemented runtime items. Items not in this list
    # are still catalogued as imported source assets, but are not falsely claimed to be gameplay items.
    item_text = read_lua_text(ROOT / "src/shared/ItemCatalog.lua")
    item_matches = re.findall(r'([A-Za-z0-9_]+)=\{Name="([^"]+)",Type="([^"]+)"', item_text)
    manifest_text = read_lua_text(ROOT / "src/shared/AssetManifest.lua")
    icon_section = re.search(r'Manifest\.ItemIconByItem\s*=\s*\{(.*?)\n\}', manifest_text, re.S)
    icon_map = {}
    if icon_section:
        icon_map = dict(re.findall(r'([A-Za-z0-9_]+)\s*=\s*"([^"]+)"', icon_section.group(1)))
    inventory_groups = {"Items": ids.get("Textures", {}).get("Items", {}),
                        "ItemIcons": ids.get("Textures", {}).get("ItemIcons", {})}
    item_rows = []
    for item_id, display, item_type in item_matches:
        slug = icon_map.get(item_id, snake_item(item_id))
        icon_id = inventory_groups["ItemIcons"].get(slug)
        icon_group = "ItemIcons"
        if icon_id is None:
            icon_id = inventory_groups["Items"].get(slug)
            icon_group = "Items"
        if icon_id is None:
            icon_group, icon_id = "", ""
            icon_status = "NoMappedIcon"
        else:
            aid = numeric_id(icon_id)
            icon_status = status_by_id.get(aid, "Unknown") if aid else "MissingId"
            icon_id = aid or ""
        item_rows.append({"ItemId":item_id,"DisplayName":display,"Type":item_type,"TextureKey":slug,
                          "TextureGroup":icon_group,"AssetId":icon_id,"Status":icon_status,
                          "RuntimeUse":"Inventory/tooltip" if icon_status=="Approved" else "Roblox text fallback"})
    write_csv(DATA / "Item_Usage_Map.csv", item_rows)

    # Link source rows to real consumers in the current game. A file can be Approved
    # and available by ID without being an implemented inventory item or a generated prop.
    used_block_textures = {r["TextureKey"] for r in block_rows if r["TextureKey"]}
    used_model_keys = {r["ModelKey"] for r in block_rows if r["ModelKey"] and r["WorldGeneratorReference"] == "Yes"}
    used_item_keys = {r["TextureKey"] for r in item_rows if r["AssetId"]}
    client_text = read_lua_text(ROOT / "src/client/FrontierClient.client.lua")
    server_text = read_lua_text(ROOT / "src/server/Main/init.server.lua") + read_lua_text(ROOT / "src/server/Main/Services/EnemyService.lua")
    particle_calls = set(re.findall(r'spawnParticleEffect\("([^"]+)"', client_text))
    particle_prefixes = {re.match(r"^(.*)_\d+$", key).group(1) if re.match(r"^(.*)_\d+$", key) else key for key in particle_calls}
    used_entities = set(re.findall(r'Sprite="([^"]+)"', server_text))
    model_gallery = set((ids.get("Models", {}).get("Nautilus", {}) or {}).keys())
    system_rows = []
    for row in rows:
        key, group = row["Key"], row["Group"]
        active_consumer = "Library only; not currently bound"
        if row["AssetType"] == "Model":
            active_consumer = "Procedural world/dungeon model" if key in used_model_keys else ("BlockCatalog model; not yet placed by current WorldGenerator" if any(r["ModelKey"] == key for r in block_rows) else "Nautilus model gallery/catalog")
        elif group == "Blocks":
            active_consumer = "BlockCatalog texture" if key in used_block_textures else "Approved block texture library; no current BlockCatalog binding"
        elif group in {"Items", "ItemIcons"}:
            active_consumer = "Implemented ItemCatalog icon" if key in used_item_keys else "Item texture library; not an implemented item binding"
        elif group == "UI":
            active_consumer = "Active UI/font key" if key in client_text else "Available UI texture; no direct current client reference"
        elif group == "Particles":
            prefix = re.match(r"^(.*)_\d+$", key)
            prefix = prefix.group(1) if prefix else key
            active_consumer = "Active FX animation/particle" if prefix in particle_prefixes or key in client_text else "Available FX frame; not currently called by gameplay"
        elif group == "Entities":
            active_consumer = "Active enemy sprite" if key in used_entities else "Available entity sprite; not currently assigned to an enemy"
        system_rows.append({
            "Key": key, "Group": group, "AssetType": row["AssetType"],
            "AssetId": row["AssetId"], "Status": row["Status"],
            "Consumer": row["Role"], "CurrentGameBinding": active_consumer,
            "WorldOrSystem": row["BiomeOrSystem"], "PlacementRule": row["PlacementRule"],
            "RuntimePolicy": "Approved and available" if row["UsableAtRuntime"] else "Not approved/failed: must not be referenced; use approved fallback",
        })
    write_csv(DATA / "Asset_System_Usage_Map.csv", system_rows)

    # Explicitly report every model ID listed by the project's Nautilus manifest,
    # including source models that were not exported/uploaded as GLB.
    model_manifest_text = manifest_text
    model_section = re.search(r'Manifest\.NautilusModelList\s*=\s*\{(.*?)\n\}', model_manifest_text, re.S)
    manifest_model_ids = re.findall(r'"([^"]+)"', model_section.group(1)) if model_section else sorted(model_rows)
    fallback_section = re.search(r'Manifest\.FaithfulFallback\s*=\s*\{(.*?)\n\}', manifest_text, re.S)
    faithful_fallbacks = dict(re.findall(r'\["([^"]+)"\]\s*=\s*"([^"]+)"', fallback_section.group(1))) if fallback_section else {}
    texture_fallback_section = re.search(r'Manifest\.TextureFallback\s*=\s*\{(.*?)\n\}', manifest_text, re.S)
    texture_fallbacks = dict(re.findall(r'([A-Za-z0-9_]+)\s*=\s*"([^"]+)"', texture_fallback_section.group(1))) if texture_fallback_section else {}
    for key, value in texture_fallbacks.items():
        faithful_fallbacks.setdefault(key, value)
    block_model_rows = {r["ModelKey"]: r for r in block_rows if r["ModelKey"]}
    model_usage_rows=[]
    for model_id in sorted(set(manifest_model_ids) | set(model_rows)):
        upload=model_rows.get(model_id,{})
        if model_id in faithful_fallbacks:
            fallback=faithful_fallbacks[model_id]
        elif model_id.endswith("_door"):
            fallback=model_id+"_bottom"
        elif model_id.endswith("_leaves") or model_id.endswith("_ore"):
            fallback=model_id
        else:
            fallback=model_id
        fallback_row=texture_rows.get(fallback,{})
        block_row=block_model_rows.get(model_id,{})
        is_referenced=bool(block_row.get("WorldGeneratorReference")=="Yes")
        model_status=upload.get("Status","NotUploaded/NoExportedGLB")
        fallback_status=fallback_row.get("Status","NoFallbackTexture")
        if model_status=="Approved":
            plan="Use Nautilus GLB"
        elif fallback_row.get("UsableAtRuntime"):
            plan=f"Use Faithful fallback texture: {fallback}"
        else:
            plan="Gallery/catalog only; no approved model or texture fallback"
        model_usage_rows.append({
            "ModelKey":model_id,"ModelAssetId":upload.get("AssetId",""),"ModelStatus":model_status,
            "BlockCatalogBinding":"Yes" if block_row else "No",
            "WorldGeneratorReference":"Yes" if is_referenced else "No",
            "FaithfulFallbackKey":fallback,"FallbackTextureAssetId":fallback_row.get("AssetId",""),
            "FallbackTextureStatus":fallback_status,
            "RuntimePlan":plan,
            "CriticalMissing":"Yes" if is_referenced and model_status!="Approved" and not fallback_row.get("UsableAtRuntime") else "No",
        })
    write_csv(DATA / "Model_Usage_Map.csv", model_usage_rows)

    status_count = Counter(row["Status"] for row in rows)
    missing_blocks = [r for r in block_rows if r["VisualMode"] == "ProceduralColorFallback"]
    fallback_models = [r for r in block_rows if r["ModelStatus"] in {"UploadFailed", "NotInUploadedModelMap"}]
    report = [
        "# Gameplay asset integration report", "",
        f"Registry records: **{len(rows)}**", f"Implemented block IDs parsed: **{len(block_rows)}**",
        f"Implemented items parsed: **{len(item_rows)}**", "",
        "## Moderation status", "", "| Status | Count |", "|---|---:|",
    ]
    for status, count in sorted(status_count.items()): report.append(f"| {status} | {count} |")
    critical_models = [r for r in model_usage_rows if r["CriticalMissing"] == "Yes"]
    report += ["", f"Critical missing models referenced by WorldGenerator: **{len(critical_models)}**", ""]
    if critical_models:
        for row in critical_models:
            report.append(f"- `{row['ModelKey']}`: model `{row['ModelStatus']}`, fallback `{row['FaithfulFallbackKey']}` `{row['FallbackTextureStatus']}`.")
    else:
        report.append("No critical model gap: every referenced model has an Approved Nautilus package or an Approved Faithful fallback.")
    report += ["", "## Model fallback list", ""]
    for row in fallback_models:
        report.append(f"- `{row['BlockId']}` → `{row['ModelKey']}`: {row['ModelStatus']}; visual uses `{row['VisualMode']}`.")
    report += ["", "## Blocks without an approved uploaded texture or model", ""]
    for row in missing_blocks:
        report.append(f"- `{row['BlockId']}` (texture `{row['TextureKey']}`, model `{row['ModelKey']}`) — procedural color fallback.")
    report += ["", "## How to read the maps", "",
               "`Block_Generation_Map.csv` is the implemented block catalog cross-referenced with approved texture/model IDs and whether the block ID appears in WorldGenerator.",
               "`Item_Usage_Map.csv` maps implemented ItemCatalog items to an approved inventory icon when a source image is available.",
               "`Asset_System_Usage_Map.csv` contains every uploaded key, moderation status and whether the current game actually binds it to a system or only exposes it in a library/gallery.",
               "`Model_Usage_Map.csv` audits every model key in NautilusModelList against the uploaded model IDs and Faithful fallback; CriticalMissing=Yes means a block currently referenced by WorldGenerator has neither an approved model nor approved fallback.",
               "Approved does not mean automatically placed: inventory icons belong to ItemCatalog, UI textures to client UI, particle frames to FX, entity sprites to EnemyDefs, and world props only to the relevant biome/dungeon placement rules."]
    (DATA / "Asset_Integration_Report.md").write_text("\n".join(report), encoding="utf-8")

def main():
    ids = obtain("roblox_asset_ids.json")
    state = obtain("upload_state.json")
    if not isinstance(ids.get("Textures"), dict) or not isinstance(ids.get("Models"), dict):
        raise RuntimeError("Unexpected roblox_asset_ids.json schema: expected Textures and Models")
    status_by_id = {}
    for bucket in ("images_by_hash", "models_by_hash"):
        for record in (state.get(bucket) or {}).values():
            aid = numeric_id(record.get("assetId"))
            if aid:
                status_by_id[aid] = record.get("moderationState", "Unknown")
    failed = state.get("failed") or {}

    rows = []
    approved_textures = defaultdict(dict)
    approved_models = {}
    source_groups = ids.get("Textures") or {}
    for group, entries in source_groups.items():
        if not isinstance(entries, dict):
            continue
        for key, raw_id in entries.items():
            aid = numeric_id(raw_id)
            status = status_by_id.get(aid, "Unknown") if aid else "MissingId"
            runtime_class, role, biome, rule = classify(group, key, "Image")
            rows.append({"Key": key, "Group": group, "AssetType": "Image", "AssetId": aid or "", "Status": status,
                         "RuntimeClass": runtime_class, "Role": role, "BiomeOrSystem": biome, "PlacementRule": rule,
                         "UsableAtRuntime": bool(aid and status == "Approved"), "SourceName": key})
            if aid and status == "Approved":
                approved_textures[group][key] = f"rbxassetid://{aid}"

    for key, raw_id in (ids.get("Models", {}).get("Nautilus", {}) or {}).items():
        aid = numeric_id(raw_id)
        status = status_by_id.get(aid, "Unknown") if aid else "MissingId"
        runtime_class, role, biome, rule = classify("Models", key, "Model")
        rows.append({"Key": key, "Group": "Nautilus", "AssetType": "Model", "AssetId": aid or "", "Status": status,
                     "RuntimeClass": runtime_class, "Role": role, "BiomeOrSystem": biome, "PlacementRule": rule,
                     "UsableAtRuntime": bool(aid and status == "Approved"), "SourceName": key})
        if aid and status == "Approved":
            approved_models[key] = aid

    for path, reason in failed.items():
        name = Path(path.replace("\\", "/")).name
        key = name.rsplit(".", 1)[0]
        rows.append({"Key": key, "Group": "Nautilus", "AssetType": "Model", "AssetId": "", "Status": "UploadFailed",
                     "RuntimeClass": "WorldModel", "Role": "MissingModel", "BiomeOrSystem": "fallback texture/cube",
                     "PlacementRule": str(reason), "UsableAtRuntime": False, "SourceName": name})

    # The uploaded JSON is authoritative for names/IDs. Moderation state is authoritative for use.
    rows.sort(key=lambda r: (r["AssetType"], r["Group"], r["Key"], r["Status"]))
    DATA.mkdir(exist_ok=True)
    build_gameplay_maps(ids, rows, status_by_id, failed)
    registry_json = {"source": "GitHub roblox_asset_ids.json + upload_state.json", "approvedOnlyRuntime": True, "assets": rows}
    (DATA / "Asset_Registry.json").write_text(json.dumps(registry_json, ensure_ascii=False, indent=2), encoding="utf-8")
    with (DATA / "Asset_Registry.csv").open("w", newline="", encoding="utf-8-sig") as f:
        writer = csv.DictWriter(f, fieldnames=list(rows[0].keys()) if rows else ["Key"])
        writer.writeheader(); writer.writerows(rows)

    counts = Counter((r["AssetType"], r["Status"]) for r in rows)
    summary_lines = ["# Vertical Frontier — Asset Registry Summary", "", f"Total rows: **{len(rows)}**", "", "| Asset type | Status | Count |", "|---|---|---:|"]
    for (kind, status), count in sorted(counts.items()):
        summary_lines.append(f"| {kind} | {status} | {count} |")
    summary_lines += ["", "Only `Approved` assets are emitted to the runtime ID module. Reviewing, Rejected, MissingId and UploadFailed remain visible in CSV/JSON but cannot be required by generation."]
    (DATA / "Asset_Status_Summary.md").write_text("\n".join(summary_lines), encoding="utf-8")

    # Luau ID map. All groups are kept; only Approved values are included.
    def emit_table(name, mapping, indent=0):
        pad = "    " * indent
        out = [pad + "[" + name + "] = {"]
        for key in sorted(mapping):
            val = mapping[key]
            if isinstance(val, dict): out += emit_table(lua_quote(key), val, indent + 1)
            else: out.append("    " * (indent + 1) + f"[{lua_quote(key)}] = {lua_quote(str(val))},")
        out.append(pad + "},")
        return out
    lua_lines = ["-- Generated by tools/sync_asset_registry.py. Approved assets only.", "return {", "    Textures = {"]
    for group in sorted(approved_textures):
        lua_lines += emit_table(lua_quote(group), approved_textures[group], 2)
    lua_lines += ["    },", "    Models = {", "        Nautilus = {"]
    for key in sorted(approved_models):
        lua_lines.append(f"            [{lua_quote(key)}] = {lua_quote(approved_models[key])},")
    lua_lines += ["        },", "    },", "}"]
    SHARED.mkdir(parents=True, exist_ok=True)
    (SHARED / "UploadedAssetIds.lua").write_text("\n".join(lua_lines) + "\n", encoding="utf-8")

    # Semantic registry for gameplay systems. Each approved asset gets a role and
    # a system bucket; UI/particles/items are not incorrectly treated as terrain.
    pools = defaultdict(set)
    role_to_pool = {
        "TerrainTexture": "TerrainTextures", "OreTexture": "OreTextures",
        "TreeTexture": "TreeTextures", "SurfaceFloraTexture": "SurfaceFloraTextures",
        "AquaticTexture": "AquaticTextures", "CaveFloraTexture": "CaveFloraTextures",
        "StructureTexture": "StructureTextures", "FurnitureTexture": "FurnitureTextures",
        "BuildingTexture": "BuildingTextures", "Door": "DoorModels", "Hatch": "HatchModels",
        "Barrier": "BarrierModels", "Canopy": "CanopyModels", "OreNode": "OreModels",
        "AquaticPlant": "AquaticModels", "CavePlant": "CavePlantModels", "SurfaceFlora": "SurfaceFloraModels",
        "Furniture": "FurnitureModels", "Mechanism": "MechanismModels", "Prop": "PropModels",
        "Food": "FoodItems", "ToolWeapon": "ToolItems", "Equipment": "EquipmentItems",
        "Transport": "TransportItems", "MaterialOrUtility": "MaterialItems", "GameItemIcon": "ItemIconKeys",
        "UI": "UIKeys", "Particle": "ParticleKeys", "EnemySprite": "EntityKeys",
    }
    for r in rows:
        if not r["UsableAtRuntime"]:
            continue
        pool_name = role_to_pool.get(r["Role"])
        if pool_name:
            pools[pool_name].add(r["Key"])
        if r["AssetType"] == "Image" and r["Group"] == "Blocks":
            pools["BlockTextures"].add(r["Key"])
        elif r["AssetType"] == "Model" and r["Group"] == "Nautilus":
            pools["ModelIds"].add(r["Key"])
    pool_lines = ["-- Generated by tools/sync_asset_registry.py. Only Approved assets are exposed to runtime.", "return {", "    Generated = true,"]
    for pool_name in sorted(pools):
        pool_lines.append(f"    {pool_name} = {{")
        for value in sorted(pools[pool_name]):
            pool_lines.append(f"        [{lua_quote(value)}] = true,")
        pool_lines.append("    },")
    pool_lines.append("}")
    (SHARED / "WorldAssetPools.lua").write_text("\n".join(pool_lines) + "\n", encoding="utf-8")

    # A directly queryable registry is useful for tools, galleries and QA panels.
    registry_lines = ["-- Generated by tools/sync_asset_registry.py.", "return {"]
    for row in rows:
        if row["UsableAtRuntime"]:
            table_name = "Models" if row["AssetType"] == "Model" else row["Group"]
            registry_lines.append(f"    [{lua_quote(table_name + '/' + row['Key'])}] = {{ AssetId = {lua_quote(row['AssetId'])}, Role = {lua_quote(row['Role'])}, Placement = {lua_quote(row['PlacementRule'])} }},")
    registry_lines.append("}")
    (SHARED / "AssetRegistry.lua").write_text("\n".join(registry_lines) + "\n", encoding="utf-8")

    print(f"Registry rows: {len(rows)}")
    print(f"Approved texture keys: {sum(len(v) for v in approved_textures.values())}")
    print(f"Approved Nautilus model keys: {len(approved_models)}")
    print(f"Pending/rejected/failed rows: {sum(1 for r in rows if not r['UsableAtRuntime'])}")
    print(f"Wrote: {DATA / 'Asset_Registry.csv'}")
    print(f"Wrote: {SHARED / 'UploadedAssetIds.lua'}")
    print(f"Wrote: {SHARED / 'WorldAssetPools.lua'}")
    print(f"Wrote: {SHARED / 'AssetRegistry.lua'}")
    print(f"Wrote: {DATA / 'Block_Generation_Map.csv'}")
    print(f"Wrote: {DATA / 'Item_Usage_Map.csv'}")
    print(f"Wrote: {DATA / 'Asset_System_Usage_Map.csv'}")
    print(f"Wrote: {DATA / 'Model_Usage_Map.csv'}")

if __name__ == "__main__":
    try: main()
    except Exception as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        sys.exit(1)
