# Vertical Frontier — generated asset package

- 12 new original GLB models, grouped into four ZIP parts under `vertical_slice_part_01..04.zip`.
- Every model has its own unique 512x512 PNG base-color texture and JSON manifest; the PNG is embedded inside its GLB.
- Three new 1440x810 tower-interior biome backdrops are stored directly in `Assets/Textures/Back` and also packaged in `tower_interior_backdrops.zip`.
- Model categories in the vertical slice: creature, NPC, 3 flora assets, 2 ores, 2 props, 1 tree, 1 dungeon architecture prop, 1 ocean creature.
- The tower halls are original enclosed interiors: vaulted inner ceiling, receding galleries, columns, arches, windows and biome dressing. They are not outdoor landscapes.

To prepare the generator output, extract all four `vertical_slice_part_*.zip` files into `AI_ASSET_GENERATOR/output` (merge folders), then run `python AI_ASSET_GENERATOR/tools/validate_assets.py AI_ASSET_GENERATOR/output`.

No existing mesh or background was reused as final geometry or final art. No game code, registries or Roblox asset IDs were changed; runtime integration/upload remains a separate step.
