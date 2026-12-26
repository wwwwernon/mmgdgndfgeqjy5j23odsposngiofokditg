# Референсы и ограничения лицензий

Краткий индекс источников, использованных при разработке художественного направления и ТЗ для генерации ассетов.

## Визуальные референсы

- [Terraria — официальный сайт](https://terraria.org/): логика биомов, читаемые предметы/боссы, выразительная пиксельная графика.
- [Terraria bosses modelled in 3D](https://polysthetic.com/terraria-bosses-modelled-in-3d/): сторонняя интерпретация террариевских силуэтов в low-poly 3D; смотреть подход, не копировать модели.
- [Terraria Queen Bee 3D fan art](https://dribbble.com/shots/14169212-Terraria-Boss-Queen-Bee): референс простого объёмного босса.
- [Ravenlok — Xbox Wire](https://news.xbox.com/en-us/2023/05/03/ravenlok-preview/): voxel-эстетика, крупные формы, свет и цвет.
- [Made in Abyss](https://madeinabyss.com/): вертикальные экосистемы, масштаб, слои, опасная флора.
- [Tower of God](https://www.webtoons.com/en/fantasy/tower-of-god/list?title_no=95): идея огромного внутреннего мира и этажей.

## Технические референсы

- [Roblox Importer](https://create.roblox.com/docs/studio/importer)
- [Roblox mesh requirements](https://create.roblox.com/docs/parts/meshes)
- [Roblox texture specifications](https://create.roblox.com/docs/art/modeling/texture-specifications)
- [Roblox SurfaceAppearance and alpha](https://create.roblox.com/docs/art/modeling/surface-appearance)
- [Blender glTF 2.0 export manual](https://docs.blender.org/manual/en/latest/addons/import_export/scene_gltf2.html)

## GitHub-источники моделей

### YGOMCModels
- Repository: https://github.com/iconmaster5326/YGOMCModels
- Автор README прямо пишет, что выложил созданные им модели в открытый доступ и просит указывать авторство; в FAQ подтверждает, что речь идёт обо всех моделях, созданных в рамках проекта.
- Важно: это модели монстров Yu-Gi-Oh!. Разрешение автора модели не равно разрешению правообладателя на узнаваемый дизайн монстра. Не переносить в игру готовые узнаваемые силуэты, лица, детали карт или названия. Допустимо рассматривать только общий технический приём построения простых Blockbench-моделей; для коммерческой версии безопаснее создавать оригинальные меши.

### mobs_mc
- Repository: https://github.com/maikerumine/mobs_mc
- License file: https://github.com/maikerumine/mobs_mc/blob/master/LICENSE-media.md
- В LICENSE-media.md сказано, что модели сделаны 22i и распространяются по GPLv3; текстуры имеют смешанные лицензии CC0, CC BY 3.0, CC BY-SA 4.0, GPLv3, MIT и LGPL 2.1, причём происхождение надо проверять на уровне конкретного файла.
- Перекраска текстуры не отменяет лицензию исходной модели. В этой задаче лучше использовать репозиторий как референс форм/масштабов, а финальные ассеты генерировать заново.

### Figura Blue Archive Crafters
- Repository: https://github.com/Gakuto1112/FiguraBlueArchiveCrafters
- License: https://github.com/Gakuto1112/FiguraBlueArchiveCrafters/blob/main/LICENSE
- Репозиторий прямо отделяет авторские mesh/texture data от IP Blue Archive. Права на дизайн персонажей, мотивы и брендинг остаются у NEXON Games/Yostar; лицензия проекта говорит, что коммерческое использование проекта в целом запрещено в рамках официальных правил.
- Не использовать узнаваемых персонажей и их модели в финальных ассетах. Можно смотреть только на техническую простоту chibi-пропорций и организации модели/аватара.

## Обязательное правило происхождения

Каждая заимствованная модель/текстура должна иметь отдельную запись provenance: URL, автор, конкретный файл, лицензия, дата получения, требуемая атрибуция и список изменений. Если источник или правообладатель неясен — файл не включать в релиз. Предпочтительный режим — полностью оригинальные меши и текстуры.
