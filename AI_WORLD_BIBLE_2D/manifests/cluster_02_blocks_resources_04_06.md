# Manifest — cluster 02: BLOCKS + RESOURCE NODES, biomes 04–06

- Status: #СГЕНЕРИРОВАНО
- Image: production raster generated and displayed in ChatGPT chat on 2026-12-26.
- Image copy in repository: not yet uploaded; see folder `AI_WORLD_BIBLE_2D/кластеры/`.
- Sheet layout: three biome bands. Each band has the planned 18 BLOCKS/WALLS + 3 resource blocks. The generator also rendered one extra decorative tile in each biome band; mark as bonus, exclude from the 1292 budget.
- Style: 3D pixel-art / voxel-inspired low-poly; isometric, neutral ambient, isolated voxel assets.
- Critical resource rule: for all assets from biome 04 onward, mineral ore is embedded in the host-rock block Minecraft-style. Every ore is a complete mineable block with visible mineral flecks on one or more faces, not a loose pile or surface prop.
- Grid/mechanics: full blocks align to one voxel cell. Wall/step/slab/arch shapes are grid-aligned placeable/minable modules.

## 04. Солёное Зеркало / Saltglass Littoral

Positions are left-to-right, top-to-bottom. The first 18 budget assets are base blocks/modules; positions 20–22 are the three budget resource blocks. Position 19 is the unbudgeted bonus decorative tile.

| Pos. | ID | Asset description |
|---:|---|---|
| 01 | `block_saltglass_littoral_saltstone_full_001` | Цельный куб белой соляной породы |
| 02 | `block_saltglass_littoral_saltstone_weathered_001` | Выветренный куб соли с трещинами и потемневшими швами |
| 03 | `block_saltglass_littoral_stratified_saltstone_001` | Слоистый блок соли и прибрежного сланца |
| 04 | `block_saltglass_littoral_shellstone_porous_001` | Пористый ракушечный камень |
| 05 | `module_saltglass_littoral_straight_wall_001` | Прямой сегмент соляной каменной стены |
| 06 | `module_saltglass_littoral_corner_wall_001` | Угловой стеновой блок |
| 07 | `module_saltglass_littoral_outer_corner_001` | Внешний угловой стеновой блок |
| 08 | `module_saltglass_littoral_wall_panel_001` | Вертикальная панель слоистой прибрежной стены |
| 09 | `module_saltglass_littoral_wall_cap_001` | Верхняя/торцевая заглушка стены |
| 10 | `module_saltglass_littoral_pillar_base_001` | Основание соляной колонны |
| 11 | `module_saltglass_littoral_pillar_shaft_001` | Секция колонны |
| 12 | `module_saltglass_littoral_lintel_001` | Каменная перемычка |
| 13 | `block_saltglass_littoral_tidal_slab_001` | Плита мелководного уступа |
| 14 | `block_saltglass_littoral_step_001` | Ступенчатый модуль |
| 15 | `block_saltglass_littoral_double_step_001` | Двойная ступень, grid-aligned |
| 16 | `block_saltglass_littoral_ramp_001` | Наклонный переходный блок |
| 17 | `module_saltglass_littoral_channel_arch_001` | Короткий арочный соединитель приливного канала |
| 18 | `module_saltglass_littoral_drain_connector_001` | Соединительный модуль дренажного прохода |
| 19 | `block_saltglass_littoral_decorative_tidal_tile_bonus_001` | **БОНУС, не в бюджете:** квадратный декоративный тайл с концентрическим рисунком |
| 20 | `ore_saltglass_littoral_salitite_in_saltstone_001` | Цельный соляной host block с холодно-голубыми вкраплениями Салитита |
| 21 | `ore_saltglass_littoral_brinite_in_tidal_shale_001` | Цельный блок тёмного приливного сланца с дымчато-синими прожилками Бринита |
| 22 | `ore_saltglass_littoral_shell_fluorite_in_shellstone_001` | Цельный ракушечный известняк с кремово-розовыми точками Ракушечного флюорита |

## 05. Стеклянный Риф / Glasswake Reef

| Pos. | ID | Asset description |
|---:|---|---|
| 01 | `block_glasswake_reef_coralstone_full_001` | Цельный блок живого кораллового камня |
| 02 | `block_glasswake_reef_coralstone_weathered_001` | Выветренный коралловый блок с полостями |
| 03 | `block_glasswake_reef_layered_lagoonstone_001` | Слоистый блок бирюзовой лагунной породы |
| 04 | `block_glasswake_reef_saltglass_inclusion_001` | Блок рифовой породы со стеклянной соляной прослойкой |
| 05 | `module_glasswake_reef_straight_reef_wall_001` | Прямой стеновой сегмент из коралловой кладки |
| 06 | `module_glasswake_reef_corner_wall_001` | Угловой рифовый стеновой блок |
| 07 | `module_glasswake_reef_outer_corner_001` | Внешний угол коралловой стены |
| 08 | `module_glasswake_reef_wall_panel_001` | Вертикальная рифовая стеновая панель |
| 09 | `module_glasswake_reef_wall_cap_001` | Верхняя заглушка стенового сегмента |
| 10 | `module_glasswake_reef_pillar_base_001` | Основание коралловой опоры |
| 11 | `module_glasswake_reef_pillar_shaft_001` | Секция рифовой колонны |
| 12 | `module_glasswake_reef_lintel_001` | Коралловая перемычка |
| 13 | `block_glasswake_reef_lagoon_slab_001` | Плита лагунной террасы |
| 14 | `block_glasswake_reef_step_001` | Ступень из кораллового камня |
| 15 | `block_glasswake_reef_double_step_001` | Двойная ступенчатая секция |
| 16 | `block_glasswake_reef_ramp_001` | Наклонный переходный блок |
| 17 | `module_glasswake_reef_arch_connector_001` | Короткий арочный соединитель рифового прохода |
| 18 | `module_glasswake_reef_channel_connector_001` | Соединитель канала между коралловыми модулями |
| 19 | `block_glasswake_reef_decorative_reef_tile_bonus_001` | **БОНУС, не в бюджете:** плоский квадратный тайл с бирюзовым концентрическим рисунком |
| 20 | `ore_glasswake_reef_lagunite_in_coralstone_001` | Цельный бирюзовый коралловый host block с вкраплениями Лагунита |
| 21 | `ore_glasswake_reef_pearlnacre_in_limestone_001` | Цельный светлый рифовый известняк с розовыми вкраплениями Перламутрита |
| 22 | `ore_glasswake_reef_amethyst_in_reefstone_001` | Цельный фиолетовый рифовый host block с призматическими включениями Рифового аметиста |

## 06. Медные Бадленды / Copperstep Badlands

| Pos. | ID | Asset description |
|---:|---|---|
| 01 | `block_copperstep_badlands_red_sandstone_full_001` | Цельный куб красного песчаника |
| 02 | `block_copperstep_badlands_red_sandstone_weathered_001` | Выветренный красный песчаник с осыпающимися углами |
| 03 | `block_copperstep_badlands_stratified_sandstone_001` | Слоистый песчаниковый блок |
| 04 | `block_copperstep_badlands_bone_inclusion_001` | Песчаник с костяным включением |
| 05 | `module_copperstep_badlands_straight_wall_001` | Прямой стеновой сегмент красного песчаника |
| 06 | `module_copperstep_badlands_corner_wall_001` | Угловой стеновой блок |
| 07 | `module_copperstep_badlands_outer_corner_001` | Внешний угол стены |
| 08 | `module_copperstep_badlands_wall_panel_001` | Вертикальная панель каньонной породы |
| 09 | `module_copperstep_badlands_wall_cap_001` | Верхняя заглушка стены |
| 10 | `module_copperstep_badlands_pillar_base_001` | Основание песчаниковой опоры |
| 11 | `module_copperstep_badlands_pillar_shaft_001` | Секция колонны |
| 12 | `module_copperstep_badlands_lintel_001` | Песчаниковая перемычка |
| 13 | `block_copperstep_badlands_canyon_slab_001` | Плита красного террасного камня |
| 14 | `block_copperstep_badlands_step_001` | Ступенчатый блок |
| 15 | `block_copperstep_badlands_double_step_001` | Двойная ступенчатая секция |
| 16 | `block_copperstep_badlands_ramp_001` | Наклонный переходный блок |
| 17 | `module_copperstep_badlands_arch_connector_001` | Короткий каньонный арочный соединитель |
| 18 | `module_copperstep_badlands_bone_bridge_connector_001` | Соединитель костяного моста |
| 19 | `block_copperstep_badlands_decorative_canyon_tile_bonus_001` | **БОНУС, не в бюджете:** квадратный декоративный песчаниковый тайл |
| 20 | `ore_copperstep_badlands_cuprite_in_red_sandstone_001` | Цельный красный песчаник с оранжевыми вкраплениями Куприта |
| 21 | `ore_copperstep_badlands_ochrite_in_ochre_sandstone_001` | Цельный охристый песчаник с золотистыми включениями Охрита |
| 22 | `ore_copperstep_badlands_bone_ferrite_in_fossil_bone_001` | Цельная окаменевшая костяная порода с бирюзовыми включениями Костяного феррита |

## Ore identity update

The three resource blocks in each section are now identified as that biome's unique minerals: 04 — Салитит, Бринит, Ракушечный флюорит; 05 — Лагунит, Перламутрит, Рифовый аметист; 06 — Куприт, Охрит, Костяной феррит. All are interpreted as embedded mineral inclusions in host rock; no ore type is shared between these biomes.

## Count and counting note

- Биом 04: 18 бюджетных BLOCKS/WALLS + 3 resource blocks = 21; +1 декоративный бонус-тайл не засчитан.
- Биом 05: 18 бюджетных BLOCKS/WALLS + 3 resource blocks = 21; +1 декоративный бонус-тайл не засчитан.
- Биом 06: 18 бюджетных BLOCKS/WALLS + 3 resource blocks = 21; +1 декоративный бонус-тайл не засчитан.
- **Итого: 63 budget assets / 1 image sheet, plus 3 bonus decorative tiles not counted.**
