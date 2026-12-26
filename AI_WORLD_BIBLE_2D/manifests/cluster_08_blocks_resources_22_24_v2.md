# Manifest — cluster 08 v2: BLOCKS + RESOURCE NODES, biomes 22–24

- Status: #СГЕНЕРИРОВАНО — partial acceptance; replaces cluster 08 v1.
- Image: regenerated production raster sheet shown in ChatGPT chat on 2026-12-26.
- Raster file delivered in chat: `cluster_08_redo_v2.png` (1536×1024).
- Generation: exactly one image-generation call, one image output (n=1).
- Planned budget: 18 base BLOCKS/WALLS + 3 ore blocks per biome = 63 assets.
- Accepted in v2: 57 assets (19 per biome: 16 base modules + 3 ore blocks).
- Missing: 2 base modules per biome, 6 base modules total. Do not assign IDs or count absent slots.
- Previous v1 acceptance of 60 is superseded; only v2 count of 57 is current.
- No bonus pieces were counted in this version.
- Ore texture freedom: each ore has an expressive biome-specific surface, but remains a full cubic, grid-aligned, placeable/minable voxel block.

## 22. Механический Некрополь / Clockwork Ossuary

**Lore anchor:** кладбище остановившихся машин; огромные шестерни, пустые корпуса лифтов, механические скелеты и кабельные гнёзда. Растения питаются остаточным теплом и электрическими разрядами. Геометрия — не обычная кирпичная крепость, а окаменевшие каркасы приводов, машинные рёбра, направляющие, шестерёнчатые перемычки и кабельные каналы.

| Pos. | ID | Asset description |
|---:|---|---|
| 01 | `block_clockwork_ossuary_ironstone_drive_001` | Цельный тёмный железистый куб с вросшим круглым гнездом старого привода |
| 02 | `block_clockwork_ossuary_gearstrata_001` | Слоистая порода с диагональными зубчатыми металлическими сегментами |
| 03 | `module_clockwork_ossuary_piston_spine_001` | Вертикальный корпус из нескольких остановившихся поршней |
| 04 | `module_clockwork_ossuary_exposed_gear_ring_001` | Толстое механическое кольцо с массивными зубьями, закреплённое в каменном гнезде |
| 05 | `module_clockwork_ossuary_lift_rail_pair_001` | Пара старых направляющих пустого грузового лифта |
| 06 | `module_clockwork_ossuary_dead_actuator_post_001` | Вертикальная стойка с вмурованным приводом и пустым гнездом питания |
| 07 | `block_clockwork_ossuary_gearbox_core_001` | Блок корпуса редуктора с латунными стяжками |
| 08 | `module_clockwork_ossuary_cable_bay_frame_001` | Рамный блок кабельного гнезда с выгоревшими контактами |
| 09 | `module_clockwork_ossuary_twin_drive_column_001` | Двойная колонна из сегментов лифтового привода |
| 10 | `module_clockwork_ossuary_bent_machine_rib_001` | Изогнутое ребро механического скелета |
| 11 | `module_clockwork_ossuary_lift_casing_tower_001` | Узкий корпус пустого лифта с продольными пазами |
| 12 | `module_clockwork_ossuary_broken_gear_pedestal_001` | Низкое основание с фрагментом зубчатого механизма |
| 13 | `module_clockwork_ossuary_vertical_rail_post_001` | Высокая стойка-направляющая с открытым пазом |
| 14 | `module_clockwork_ossuary_machine_bridge_arch_001` | Сегмент рамы-моста из механических рёбер |
| 15 | `block_clockwork_ossuary_recessed_drive_plate_001` | Плоская квадратная крышка приводного узла |
| 16 | `block_clockwork_ossuary_brass_cable_slab_001` | Низкая плита с вросшим латунным кабельным каналом |
| 17 | `ore_clockwork_ossuary_gearite_in_ironstone_001` | **Шестерит:** полный куб тёмной железистой породы с несколькими диагонально вросшими зубчатыми сегментами; края шестерён срослись с железной матрицей |
| 18 | `ore_clockwork_ossuary_brasstone_in_industrial_conglomerate_001` | **Латунит:** цельный промышленный конгломерат с широкими тускло-золотыми лентами и заклёпочными перемычками |
| 19 | `ore_clockwork_ossuary_currentite_in_conductive_shale_001` | **Токовит:** полный блок проводящего сланца с ветвящейся сетью кобальтово-синих стеклянных каналов, как застывшая молния |

**Не хватает 2 базовых модулей** до плановой нормы 18; слоты 17–18 базовой категории не заполнены. Здесь три руды занимают позиции 17–19 в визуальном manifest, а не добавляются к отсутствующим слотам.

## 23. Чёрная Кузня / Black Furnace

**Lore anchor:** перегретый промышленный слой; лавовые каналы между обсидиановыми островами, гигантские печи, соединённые коллекторами, вертикальные трубы выбрасывают пар. Формы — оплавленная индустриальная геология, литейные камеры, жаростойкие перемычки, трубные секции и застывшие потоки. Не обычная средневековая крепость.

| Pos. | ID | Asset description |
|---:|---|---|
| 01 | `block_black_furnace_obsidian_lava_core_001` | Чёрный вулканический куб с внутренними застывшими лавовыми каналами |
| 02 | `block_black_furnace_refractory_basalt_001` | Жаростойкий базальт с обугленными гранями |
| 03 | `module_black_furnace_double_smoker_001` | Сдвоенная вертикальная секция чёрного дымаря |
| 04 | `module_black_furnace_furnace_shaft_001` | Узкий вертикальный корпус печного коллектора |
| 05 | `module_black_furnace_lava_gate_frame_001` | Рамный блок лавового шлюза с каналом внутри |
| 06 | `module_black_furnace_vented_collector_001` | Сегмент парового коллектора с вертикальной выпускной щелью |
| 07 | `module_black_furnace_slag_wall_001` | Стеновая панель с застывшими слоями шлака |
| 08 | `module_black_furnace_thermal_arch_001` | Арочный сегмент над узким лавовым каналом |
| 09 | `module_black_furnace_refractory_corner_001` | Угловой блок жаростойкой стенки |
| 10 | `module_black_furnace_vertical_exhaust_001` | Высокая секция выпускной трубы с внутренними рёбрами |
| 11 | `module_black_furnace_lava_channel_pier_001` | Пирс-опора над лавовым каналом |
| 12 | `module_black_furnace_heat_sink_base_001` | Основание массивного теплоотводящего корпуса |
| 13 | `module_black_furnace_smelt_bay_frame_001` | Рамный блок литейной камеры |
| 14 | `module_black_furnace_service_column_001` | Узкая колонна ремонтного коллектора |
| 15 | `module_black_furnace_thermal_bridge_001` | Короткий мостовой сегмент с жаровым швом |
| 16 | `block_black_furnace_molten_slab_001` | Плита из оплавленного чёрного камня с узкой оранжевой линией внутри |
| 17 | `ore_black_furnace_obsidianite_in_volcanic_rock_001` | **Обсидианит:** полный куб чёрной породы с острыми тёмно-фиолетовыми стеклянными пластинами внутри граней |
| 18 | `ore_black_furnace_furnacite_in_refractory_basalt_001` | **Печенит:** жаростойкий базальт с переплетёнными медно-оранжевыми металлическими лентами и краями тёмной окалины |
| 19 | `ore_black_furnace_heatopal_in_thermal_glassstone_001` | **Жароопал:** термальное стекло-камень с крупными красно-золотыми опаловыми линзами и концентрическими слоями |

**Не хватает 2 базовых модулей** до плановой нормы 18.

## 24. Нулевая Полость / Null Below

**Lore anchor:** пространство под всеми известными регионами: висящие фрагменты прежних уровней, обломки оболочки, платформы с нарушенной гравитацией, остатки первого ядра ХОР; иногда пол и потолок меняются местами. Архитектурная форма должна быть не «обычный фиолетовый портал», а фрагмент самой повреждённой пространственной конструкции: прерванные оси, отрицательные объёмы, перевёрнутые опоры, пластины с нарушенным порядком, взаимно несовместимые направления.

| Pos. | ID | Asset description |
|---:|---|---|
| 01 | `block_null_below_shell_void_cube_001` | Полный куб оболочки с квадратной пустотой внутри видимой грани |
| 02 | `block_null_below_phase_basalt_001` | Тёмный фазовый базальт с парными смещёнными фиолетовыми включениями |
| 03 | `block_null_below_chorite_memory_stone_001` | Тёмный минерализованный блок с серебристо-бирюзовыми нитями Хорита |
| 04 | `module_null_below_inverted_axis_column_001` | Опора с верхней и нижней частями, ориентированными как будто в противоположные стороны |
| 05 | `module_null_below_fragmented_shell_wall_001` | Стенка из несовпадающих фрагментов оболочки, собранных в один grid-aligned модуль |
| 06 | `module_null_below_offset_lift_frame_001` | Рама разбитого лифта с визуально сдвинутыми направляющими |
| 07 | `module_null_below_negative_space_gate_001` | Рамный блок, в котором пустота внутри конструкции важнее самого материала |
| 08 | `module_null_below_split_plane_pillar_001` | Колонна из двух фазово-смещённых секций, остающихся одним игровым модулем |
| 09 | `module_null_below_phase_arch_segment_001` | Прерванный арочный сегмент с нарушенной осью симметрии |
| 10 | `module_null_below_inverted_platform_support_001` | Опора платформы, у которой часть формы перевёрнута на нижнюю грань |
| 11 | `module_null_below_memory_core_mount_001` | Крепление для фрагмента ядра ХОР с тремя несовместимыми гнёздами |
| 12 | `block_null_below_void_rim_slab_001` | Плита с пустотной кромкой и цельным внешним кубическим bounds |
| 13 | `module_null_below_gravity_reversal_brace_001` | Раскос с креплениями в двух противоположных направлениях |
| 14 | `module_null_below_broken_lift_pillar_001` | Секция лифтовой стойки с разомкнутой центральной осью |
| 15 | `module_null_below_fragment_platform_001` | Фрагмент платформы с парящими внутри кубического bounds плитами |
| 16 | `module_null_below_phase_connector_001` | Соединитель двух модулей с несовпадающими фазовыми гранями |
| 17 | `ore_null_below_nullite_in_shellstone_001` | **Нуллит:** полный чёрный блок оболочки с матово-белыми минеральными кромками вокруг кубических пустот |
| 18 | `ore_null_below_phazonite_in_phase_basalt_001` | **Фазонит:** полный фазовый базальт с парными сиренево-серыми полосами, сдвинутыми относительно друг друга |
| 19 | `ore_null_below_chorite_in_core_mineral_001` | **Хорит:** тёмная минерализованная порода с асимметричными серебристо-бирюзовыми нитями вокруг перламутровых узлов |

**Не хватает 2 базовых модулей** до плановой нормы 18.

## Count — v2

- Биом 22: 16 base modules + 3 ore blocks = 19 accepted / 21 planned.
- Биом 23: 16 base modules + 3 ore blocks = 19 accepted / 21 planned.
- Биом 24: 16 base modules + 3 ore blocks = 19 accepted / 21 planned.
- **Итого: 57 accepted / 63 planned.** Six missing base modules are not counted.
- v1 (60 accepted) superseded; do not add v1 and v2 together.
