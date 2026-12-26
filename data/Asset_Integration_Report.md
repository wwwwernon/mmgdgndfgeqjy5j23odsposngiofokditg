# Gameplay asset integration report

Registry records: **1975**
Implemented block IDs parsed: **191**
Implemented items parsed: **57**

## Moderation status

| Status | Count |
|---|---:|
| Approved | 1872 |
| Rejected | 1 |
| Reviewing | 100 |
| UploadFailed | 2 |

Critical missing models referenced by WorldGenerator: **0**

No critical model gap: every referenced model has an Approved Nautilus package or an Approved Faithful fallback.

## Model fallback list

- `SkyBloomPlant` → `allium`: NotInUploadedModelMap; visual uses `FaithfulSprite`.
- `OakSapling` → `oak_sapling`: NotInUploadedModelMap; visual uses `FaithfulSprite`.
- `SpruceSapling` → `spruce_sapling`: NotInUploadedModelMap; visual uses `FaithfulSprite`.
- `JungleSapling` → `jungle_sapling`: NotInUploadedModelMap; visual uses `FaithfulSprite`.
- `AcaciaSapling` → `acacia_sapling`: NotInUploadedModelMap; visual uses `FaithfulSprite`.
- `BirchSapling` → `birch_sapling`: NotInUploadedModelMap; visual uses `FaithfulSprite`.
- `CherrySapling` → `cherry_sapling`: NotInUploadedModelMap; visual uses `FaithfulSprite`.
- `ShortGrass` → `short_grass`: NotInUploadedModelMap; visual uses `FaithfulSprite`.
- `ShortDryGrass` → `short_dry_grass`: NotInUploadedModelMap; visual uses `FaithfulSprite`.
- `TallDryGrass` → `tall_dry_grass`: NotInUploadedModelMap; visual uses `FaithfulSprite`.
- `Wheat` → `wheat`: UploadFailed; visual uses `FaithfulSprite`.
- `CopperBars` → `copper_bars`: NotInUploadedModelMap; visual uses `FaithfulSprite`.
- `CopperChain` → `copper_chain`: NotInUploadedModelMap; visual uses `FaithfulSprite`.
- `IronChain` → `iron_chain`: NotInUploadedModelMap; visual uses `FaithfulSprite`.

## Blocks without an approved uploaded texture or model

- `Air` (texture ``, model ``) — procedural color fallback.
- `SmallDripleaf` (texture `small_dripleaf_top`, model ``) — procedural color fallback.
- `SeaPickle` (texture `sea_pickle`, model ``) — procedural color fallback.

## How to read the maps

`Block_Generation_Map.csv` is the implemented block catalog cross-referenced with approved texture/model IDs and whether the block ID appears in WorldGenerator.
`Item_Usage_Map.csv` maps implemented ItemCatalog items to an approved inventory icon when a source image is available.
`Asset_System_Usage_Map.csv` contains every uploaded key, moderation status and whether the current game actually binds it to a system or only exposes it in a library/gallery.
`Model_Usage_Map.csv` audits every model key in NautilusModelList against the uploaded model IDs and Faithful fallback; CriticalMissing=Yes means a block currently referenced by WorldGenerator has neither an approved model nor approved fallback.
Approved does not mean automatically placed: inventory icons belong to ItemCatalog, UI textures to client UI, particle frames to FX, entity sprites to EnemyDefs, and world props only to the relevant biome/dungeon placement rules.