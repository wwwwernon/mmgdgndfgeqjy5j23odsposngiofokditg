# ТЗ для нейросети: Vertical Frontier — полный набор 3D-мешей и 2D-боссов

Версия ТЗ: 1.0  
Цель: сгенерировать пригодный к импорту в Roblox Studio набор оригинальных игровых ассетов в стиле **Terraria 3D + Ravenlok**, с атмосферой вертикальных биомов Made in Abyss и закрытого мира Tower of God.

Это не концепт-арт и не набор красивых рендеров. Результат должен быть готов к игровому использованию: отдельные GLB-файлы, отдельные PNG-текстуры, правильные pivot/оси/UV, лёгкая геометрия, единый масштаб, прозрачность, совместимые материалы.

## 1. Главные художественные правила

**Визуальное направление**
- 3D-переосмысление Terraria: читаемые формы, короткие силуэты, выразительные пиксельные цветовые пятна, объёмные блоки и простая геометрия.
- Ravenlok: выразительный свет, насыщенные, но не кислотные цвета, крупные формы, сказочная и немного тревожная атмосфера.
- Made in Abyss: биомы должны иметь собственную экосистему, масштабы растений и минералов, вертикальные перепады и слои.
- Tower of God: ощущение огромного внутреннего пространства, далёких стен, искусственного горизонта и гигантских конструкций.
- Не копировать конкретных персонажей, монстров, логотипы или узнаваемые дизайны чужих игр/аниме. Создавать оригинальные формы по заданным биомам.

**Геометрия**
- Простые, крупные, слегка гранёные формы. Никакого фотореализма, сканирования, тонких волосков, мелкой органики или сложных скелетов.
- Основной стиль: low-poly / voxel-inspired, но не «голый Minecraft-куб». Допустимы скруглённые фаски 1–2 сегмента, крупные органические формы и ступенчатые силуэты.
- Детали моделировать геометрией только тогда, когда они меняют силуэт. Мелкие прожилки, пятна, сколы, светящиеся точки и цветовые переходы рисовать в текстуре.
- Не создавать внутренние невидимые поверхности, случайные отдельные островки геометрии, плавающие детали, тонкие плоскости без толщины.
- Никаких надписей, цифр, UI, водяных знаков, пола, подставки, окружения или презентационного рендера внутри модели.
- Каждый объект должен быть узнаваем на экране при размере примерно 48–160 пикселей по высоте.

**Материалы**
- Ровно одна основная Base Color текстура на один mesh asset.
- Один материал на один GLB. Один mesh object и один primitive на файл.
- Никаких случайных материалов, процедурных нод, внешних ссылок на файлы или зависимостей от аддонов.
- Металличность по умолчанию 0.0; для железа/кристаллических металлических частей допускается до 0.25. Roughness 0.65–0.9. Не делать зеркальный пластик.
- Цветовая карта должна содержать финальный вид объекта, включая запечённую пиксельную светотень. Не запекать в текстуру тени от воображаемого источника окружения или цветной фон.
- Для листьев, травы, крыльев и тонких деталей использовать RGBA PNG с настоящим прозрачным альфа-каналом. Никакого белого фона и белой подложки.
- Для большинства объектов использовать Opaque. Для вырезаемых листьев/крыльев — прозрачность по альфа-каналу, без серого ореола по краям.

## 2. Система координат, масштаб и pivot — обязательно

Используется вид сбоку:
- X — горизонталь экрана.
- Y — вертикаль вверх.
- Z — глубина.
- Видимая сторона модели обращена в сторону **+Z** — камера проекта расположена со стороны +Z.
- Верх модели направлен строго по +Y.
- Никакого случайного поворота на 90° или 180°.

**Масштаб проекта**
- Одна клетка игрового мира = 3.1 Roblox studs.
- В текущем импортном пайплайне модели масштабируются коэффициентом TileSize/6. Поэтому ориентир для исходного Blender-файла: **6 Blender units = одна игровая клетка**.
- Обычный блок/предмет: примерно 5.5–6 units по размеру в пределах одной клетки.
- Растение/малый проп: 2–6 units по высоте.
- Дерево/крупный объект: 12–24 units по высоте, если в имени/метаданных явно указан крупный размер.
- Мобы: обычно 4–10 units по высоте/ширине.
- Не менять единицы измерения между файлами.

**Pivot**
- Для объектов, которые ставятся на поверхность: origin в центре нижней грани (X/Z по центру, Y=0).
- Для блоков, руд, валунов и объектов, которые должны вращаться вокруг себя: origin в геометрическом центре.
- В каждом файле применять Rotation и Scale (Ctrl+A → Rotation & Scale).
- Не оставлять отрицательный Scale.
- Не помещать pivot далеко от геометрии.
- GLB должен стоять вертикально при импорте без ручной коррекции yaw.

## 3. UV и текстуры

**Пара «меш + текстура»**
- На каждый GLB обязателен свой PNG с тем же stem/именем.
- Не использовать общий атлас для разных моделей.
- Один GLB не должен ссылаться на текстуру другого объекта.
- PNG одновременно:
  1. встраивается внутрь GLB как Base Color;
  2. сохраняется отдельным файлом в `Assets/Textures/Models/<asset_id>.png`.
- UV обязателен, занимает 0–1 диапазон, без растянутых/перевёрнутых случайных островков.
- Для квадратных кубических объектов можно использовать разумный UV-развёрток всех граней; не использовать случайный трипланар.
- Текстура должна совпадать с UV конкретной модели. После генерации нейросеть должна экспортировать именно ту текстуру, которую использовала в материале.

**Размеры PNG**
- Обычные модельные текстуры: 256×256 или 512×512.
- Большие деревья/архитектурные объекты: 512×512, максимум 1024×1024.
- Блоки/тайлы: 32×32 или 64×64, бесшовные края там, где текстура повторяется.
- Не использовать 4K, если нет особой причины.
- Формат PNG, sRGB, без цветового профиля, который меняет цвета при импорте.
- Все тайловые текстуры должны быть бесшовными слева/справа и сверху/снизу, если это повторяемый блок.

## 4. Формат экспорта GLB

Для каждого 3D-ассета:
- Формат: binary glTF 2.0 — `.glb`.
- Все картинки встроены внутрь GLB. Запрещены внешние ссылки вида `C:\\...`, `file://`, относительные пути и отсутствующие image URI.
- Один mesh object, один primitive, один material, одна Base Color texture.
- Не добавлять armature, skinning, animations, shape keys, physics, cameras или lights.
- Применить трансформации; нормали должны быть корректными, без перевёрнутых граней.
- Никаких degenerate faces, non-manifold отверстий, дублирующихся поверхностей, внутренней геометрии.
- Треугольники: ориентир 100–1800 на обычный проп; для крупного уникального объекта максимум 3500. Если можно сделать форму проще без потери силуэта — упрощать.
- Mesh должен быть watertight там, где это возможно. Для листьев/лепестков допускаются двусторонние поверхности с толщиной или понятной альфа-маской.
- Импорт должен открываться в Roblox Studio без missing texture/white material.

## 5. Боссы: НЕ создавать 3D-меши

Все 12 текущих боссов сделать **2D-спрайтами как в Terraria**. Никаких GLB, костей, сложных ригов и скелетных анимаций для боссов.

Файлы:
- `Assets/Textures/Entities/boss_frostbound_warden.png`
- `Assets/Textures/Entities/boss_dune_burrower.png`
- `Assets/Textures/Entities/boss_rootbound_colossus.png`
- `Assets/Textures/Entities/boss_aerie_sentinel.png`
- `Assets/Textures/Entities/boss_cinder_wyrm.png`
- `Assets/Textures/Entities/boss_prism_seer.png`
- `Assets/Textures/Entities/boss_thorn_matriarch.png`
- `Assets/Textures/Entities/boss_mire_oracle.png`
- `Assets/Textures/Entities/boss_spore_matron.png`
- `Assets/Textures/Entities/boss_vine_stalker.png`
- `Assets/Textures/Entities/boss_toxic_alchemist.png`
- `Assets/Textures/Entities/boss_ashen_guardian.png`

**Правила для каждого босса**
- Отдельный PNG 1024×1024 RGBA, прозрачный фон.
- Один крупный читаемый силуэт, боковой ракурс, без перспективы сверху/снизу.
- Не добавлять тень на полу, фон, частицы, надписи, рамку или свечение за пределами силуэта.
- Оставить вокруг объекта прозрачное поле 5–8% от ширины холста.
- Детализация в крупных пиксельных кластерах; внешняя граница чистая, без полупрозрачного серого ореола.
- Тело полностью помещается в холст, конечности/хвост/рога не обрезаны.
- Босс должен хорошо читаться в масштабе 180–450 экранных пикселей.
- Не рисовать отдельный HP bar или nameplate — они будут созданы игрой.
- Пока нужна одна статичная поза. Дополнительные кадры/анимации не требуются.
- Ракурс и свет должны быть единообразны у всех 12 боссов.

**Визуальные направления**
- Frostbound Warden: тяжёлый ледяной страж, массивный шлем-кристалл, ледяные пластины, холодное бирюзовое свечение.
- Dune Burrower: вытянутый песчаный роющий зверь, сегментированный панцирь, крупная голова и мощные передние когти.
- Rootbound Colossus: древесный великан из корней, широкие плечи, мох, светящиеся янтарные узлы.
- Aerie Sentinel: парящий страж высот, тонкий силуэт, перьевые/кристаллические крылья, небесно-синие акценты.
- Cinder Wyrm: огненный червь-дракон, длинное сегментированное тело, базальтовая броня, внутренние лавовые трещины.
- Prism Seer: парящий кристаллический оракул, центральное ядро, несколько крупных геометрических осколков.
- Thorn Matriarch: массивное паукообразное растение, толстые шипы, цветочная корона, не использовать тонкие волоски.
- Mire Oracle: амфибийный болотный прорицатель, жаберные лепестки, мягкие биолюминесцентные пятна.
- Spore Matron: грибная матриархиня, огромная шляпка-корона, плотные споровые мешки, фиолетово-охристая палитра.
- Vine Stalker: хищник из лоз и древесных пластин, длинные передние конечности, яркий глаз-узел.
- Toxic Alchemist: оригинальное болотное существо-алхимик, округлый корпус, сосуды/железы с зелёной жидкостью, не гуманоид с узнаваемым костюмом.
- Ashen Guardian: пепельный голем, слоистая серая броня, обугленные швы, красные точки жара.

## 6. Каталог 3D-моделей — целевой объём 150+

Создать минимум **150 GLB + 150 соответствующих PNG**. Каждый файл уникальный, не делать 150 цветовых перекрасок одной и той же формы.

Имена ниже — обязательные asset IDs. Все имена lowercase snake_case.

### A. Поверхность и растительность — 30 моделей
`oak_tree_small`, `oak_tree_old`, `birch_tree_small`, `spruce_tree_tall`, `crystal_tree`, `root_tree_arch`, `hollow_stump`, `moss_stump`, `fallen_log`, `fern_cluster`, `large_fern`, `blue_fern`, `red_grass_tuft`, `glow_grass_tuft`, `tall_reed`, `bog_reed_cluster`, `sunscar_cactus`, `spine_cactus`, `desert_shrub`, `jungle_broadleaf`, `jungle_vine_hanger`, `hanging_root_bundle`, `mushroom_small_red`, `mushroom_large_glow`, `mushroom_cluster_blue`, `giant_mushroom_cap`, `spore_puff_plant`, `crystal_bloom`, `ice_bloom`, `ash_bramble`.

### B. Камни, минералы и руды — 25 моделей
`boulder_round`, `boulder_flat`, `boulder_mossy`, `basalt_boulder`, `sandstone_rock`, `ice_rock`, `crystal_cluster_blue`, `crystal_cluster_violet`, `amethyst_small`, `amethyst_tall`, `quartz_spire`, `iron_ore_vein`, `copper_ore_lump`, `gold_ore_lump`, `silver_ore_lump`, `cobalt_ore_lump`, `mythril_ore_lump`, `hellstone_lump`, `fossil_cluster`, `amber_node`, `glowstone_node`, `salt_crystal`, `sulfur_vent`, `geode_closed`, `geode_open`.

### C. Архитектура, руины и данжи — 35 моделей
`ruin_pillar_broken`, `ruin_pillar_tall`, `ruin_arch_small`, `ruin_arch_large`, `ruin_wall_fragment`, `ancient_door_frame`, `stone_door_closed`, `rootwood_door_frame`, `crystal_door_frame`, `mine_support_beam`, `mine_support_corner`, `mine_ladder_segment`, `mine_rail_segment`, `mine_rail_turn`, `mine_cart_empty`, `mine_crane_hook`, `cave_bridge_segment`, `rope_bridge_anchor`, `stone_stair_segment`, `root_stair_segment`, `dungeon_spike_trap`, `dungeon_floor_trap`, `ancient_altar_small`, `boss_altar_frost`, `boss_altar_root`, `boss_altar_prism`, `hell_fortress_gate`, `hell_fortress_tower`, `hell_fortress_wall`, `ash_obelisk`, `abyss_wall_rib`, `tower_wall_distant_chunk`, `tower_bridge_anchor`, `tower_platform_chunk`, `fossilized_city_gate`.

### D. Подземная флора и необычные экосистемы — 25 моделей
`cave_moss_patch`, `cave_moss_hanging`, `root_curtain`, `root_column`, `glow_pod_cluster`, `glow_pod_single`, `fungal_column`, `fungal_shelf`, `giant_mushroom_stalk`, `giant_mushroom_bowl`, `spore_vent`, `toxic_bulb_plant`, `toxic_lily`, `bog_lily_cluster`, `hanging_luminescent_vine`, `abyssal_anemone`, `abyssal_coral_fan`, `abyssal_coral_brain`, `fossil_fern`, `cycad_plant`, `ancient_conifer`, `giant_insect_nest`, `bone_tree`, `crystal_root_bundle`, `lava_vent_rock`.

### E. Пропсы, поселения и механизмы — 20 моделей
`wooden_barrel`, `supply_crate`, `hanging_lantern`, `stone_lantern`, `crystal_lantern`, `campfire_unlit`, `campfire_lit`, `well_stone`, `hay_bale`, `wood_fence_short`, `wood_fence_corner`, `signpost_blank`, `workbench_rustic`, `alchemy_table`, `crystal_device`, `water_pump`, `elevator_platform`, `rope_anchor`, `ancient_generator`, `fossil_skull_prop`.

### F. Простые NPC и мобы — 25 моделей
`mossling_small`, `frost_mite`, `sand_pouncer`, `cinder_slug`, `glow_tadpole`, `sky_moth`, `root_stalker_small`, `mire_leech`, `ash_crawler`, `cave_beetle`, `crystal_bat`, `spore_jelly`, `thorn_hopper`, `cave_lizard`, `abyss_fish`, `fossil_scarab`, `primeval_raptor`, `primeval_hornback`, `small_dodo_beast`, `moss_trader_npc`, `minekeeper_npc`, `fisher_npc`, `herbalist_npc`, `ruin_scholar_npc`, `ash_smith_npc`.

Итого: 30 + 25 + 35 + 25 + 20 + 25 = **160 отдельных 3D-моделей и 160 текстур**. Боссы сверху — ещё 12 отдельных 2D-спрайтов, не входят в 160 GLB.

## 7. Пакет тайлов и блоков — минимум 40 текстур

Создать отдельные seamless PNG в `Assets/Textures/Blocks/`, имя файла должно совпадать с runtime block texture key или согласованным alias:
- `grass_top`, `grass_side`, `dirt`, `stone`, `deep_stone`, `moss_block`, `rooted_dirt`, `rootwood`, `rootwood_bark`, `sand`, `red_sand`, `sandstone`, `ice`, `packed_ice`, `snow`, `mud`, `swamp_mud`, `mycelium`, `mushroom_stem`, `mushroom_cap`, `glow_moss`, `toxic_stone`, `basalt`, `blackstone`, `ash_block`, `hellstone`, `hell_brick`, `obsidian`, `crystal_stone`, `crystal_brick`, `amethyst_block`, `fossil_brick`, `ancient_brick`, `ruin_brick`, `bone_block`, `coral_block`, `coral_sand`, `ocean_stone`, `deep_ocean_stone`, `wood_planks`, `dark_wood_planks`, `mossy_brick`.

Для блоков side/top варианты должны называться согласованно, например `grass_top.png` и `grass_side.png`. Нельзя рисовать светотень, которая создаёт иллюзию выступающей геометрии на соседний блок.

## 8. Список biome-палитр

- Frost: холодный серо-синий камень, ледяные прожилки, снег, бледно-бирюзовые источники света.
- Rootwood: тёплая древесина, корни, мох, приглушённый зелёно-коричневый.
- Verdant: чистый зелёный, почва, папоротники, крупные листья.
- Sunscar: охра, красноватый песок, песчаник, сухие кусты.
- Jungle: насыщенная зелень, толстые лианы и большие листья.
- Glowfen: тёмная болотная бирюза, светящиеся грибы, влажные поверхности.
- Mushroom: охристые/красные грибы, крупные шляпки, споры.
- Toxic: грязно-зелёные минералы, мутная бирюза, токсичные светящиеся узлы.
- Cinder/Ashlands: базальт, пепел, уголь, тёплые красно-оранжевые трещины.
- Primordial/Dinosaur: древние папоротники, саговники, хвойные деревья, янтарь, кости и большие рептилии; не добавлять шахтные декорации.
- Abyssal Ocean: темно-синий/бирюзовый, кораллы и гигантские морские растения, свечение в темноте.
- Hell: чёрный базальт, пепел, лавовые трещины, обсидиан; отдельная визуальная экосистема, а не просто красная перекраска пещеры.

## 9. Строгая файловая структура

Сдавать только готовые файлы, без рендеров, blend-файлов, временных карт, скриншотов и текстовых отчётов в игровых папках:

```
Assets/
  Models/
    Nautilus/
      oak_tree_small.glb
      ...
  Textures/
    Models/
      oak_tree_small.png
      ...
    Blocks/
      grass_top.png
      ...
    Entities/
      boss_frostbound_warden.png
      ...
```

Запрещено:
- архивировать всю папку Assets повторно;
- переименовывать существующие runtime asset IDs;
- помещать разные PNG в один atlas для моделей;
- отдавать FBX/OBJ вместо GLB;
- добавлять боссов в Models/Nautilus;
- включать лицензированные чужие модели/текстуры без отдельного файла provenance.

## 10. Проверка готовности перед сдачей

Для каждого asset:
1. Открыть GLB повторно после экспорта в Blender.
2. Убедиться, что текстура видна, не белая и не потерялась.
3. Проверить направление +Z и вертикаль +Y.
4. Проверить pivot в центре основания/центре объекта согласно разделу 2.
5. Проверить размер рядом с условным кубом 6×6×6 units.
6. Проверить альфа-канал у листвы/крыльев.
7. Проверить, что файл уникальный и соответствует имени в списке.
8. Проверить импорт в Roblox Studio без ошибок и без потери материала.

В репозитории есть автоматический валидатор: `python tools/validate_generated_assets.py`. Перед загрузкой в Roblox также запустить `python tools/upload_assets.py` без флага `--upload` (dry run), проверить список и только затем загружать.

## 11. Источники визуальных и технических референсов

Референсы — для языка форм и настроения, а не для копирования чужих моделей/текстур:
- Terraria: базовая читаемость силуэта, биомные тайлы, простая форма предметов и боссов. Официальный сайт: https://terraria.org/
- 3D-интерпретация Terraria: https://polysthetic.com/terraria-bosses-modelled-in-3d/ и https://dribbble.com/shots/14169212-Terraria-Boss-Queen-Bee
- Ravenlok: voxel-пластика, освещение, насыщенные биолюминесцентные леса: https://news.xbox.com/en-us/2023/05/03/ravenlok-preview/
- Made in Abyss: визуальная идея вертикальных экосистем, огромных растений и опасных глубин: https://madeinabyss.com/
- Tower of God: ощущение закрытого гигантского пространства и этажей: https://www.webtoons.com/en/fantasy/tower-of-god/list?title_no=95
- Roblox 3D Importer: https://create.roblox.com/docs/studio/importer
- Roblox mesh requirements: https://create.roblox.com/docs/parts/meshes
- Roblox texture requirements: https://create.roblox.com/docs/art/modeling/texture-specifications
- Roblox SurfaceAppearance/alpha: https://create.roblox.com/docs/art/modeling/surface-appearance
- Blender GLB/glTF export: https://docs.blender.org/manual/en/latest/addons/import_export/scene_gltf2.html

**GitHub-репозитории, которые рассматривались**
- YGOMCModels: https://github.com/iconmaster5326/YGOMCModels — Blockbench-модели с открытым описанием автора; только как источник геометрических идей/пропорций. Не переносить узнаваемые дизайны монстров Yu-Gi-Oh! в игру. Автор просит указать его авторство; отдельно проверять лицензию каждого файла и права на исходные дизайны.
- mobs_mc: https://github.com/maikerumine/mobs_mc — модели 22i указаны как GPLv3; текстуры имеют смешанные лицензии CC0/CC BY/CC BY-SA/GPL/MIT/LGPL и отдельные записи. Не копировать текстуры; если берётся модель, сохранять GPLv3-обязательства и происхождение конкретного файла. Для закрытого/коммерческого релиза предпочтительнее только как визуальный референс.
- Figura Blue Archive Crafters: https://github.com/Gakuto1112/FiguraBlueArchiveCrafters — технический пример chibi/rig-подхода, но сами персонажи и визуальные дизайны принадлежат NEXON/Yostar; лицензия репозитория отдельно запрещает коммерческое использование проекта как целого. Не использовать персонажей/модели в финальных ассетах.

Нейросеть должна создать **оригинальные** модели. Не копировать чужие силуэты «один в один», не использовать игровые текстуры и не оставлять скрытые узнаваемые элементы исходных персонажей.
