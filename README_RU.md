# Vertical Frontier — Rojo + автоматическая загрузка ассетов

Это удобный файловый проект Roblox с единым upload-процессом. **Не нужно вручную загружать 1 774 PNG, открывать Asset Manager, заполнять CSV или копировать тысячи ID.**

## Самый короткий путь для уже загруженных ассетов

**Повторно запускать `upload_assets.bat` не нужно.** Изображения и модели уже были опубликованы. Для связи загруженных ID со скриптами достаточно Python 3 и доступа к публичному GitHub JSON.

1. Запустите `sync_asset_registry.bat`. Он скачает `roblox_asset_ids.json` и `upload_state.json` из репозитория, сформирует полный реестр и исключит из runtime всё, что имеет статус Reviewing/Rejected/Failed. BAT также автоматически пересоберёт place-файл.
2. Этот же BAT автоматически пересоберёт `VerticalFrontier.rbxlx` из актуальных исходников и одобренных ID. Отдельно запускать `build_place.bat` не нужно.
3. Если используете Rojo live-sync, перезапустите/переподключите Rojo plugin, чтобы Studio получила изменённые Luau-модули. Либо откройте пересобранный `.rbxlx`.
4. Запускайте Play.

Open Cloud API key для синхронизации реестра не нужен. Он требовался только для первоначальной загрузки ассетов, которая уже выполнена.

Полная инструкция: **`docs/ASSET_REGISTRY_AND_WORLDGEN_RU.md`**. Подробности первоначальной загрузки сохранены в **`docs/ASSETS_AUTOMATION_RU.md`**.

## Что Rojo делает и чего не делает

Rojo управляет скриптами и деревом Instances. Сам он не публикует PNG/GLB в Roblox Asset CDN и не создаёт asset IDs. Эту отдельную задачу выполняет `tools/upload_assets.py` через официальный Open Cloud Assets API. После получения IDs модуль автоматически обновляется; сервер загружает Nautilus Model packages через `AssetService:LoadAssetAsync` по требованию.

## Важные файлы

- `default.project.json` — Rojo project mapping.
- `rokit.toml` — закреплённая версия Rojo.
- `src/shared/UploadedAssetIds.lua` — автоматически генерируемые ID.
- `src/server/Main/Services/AssetResolver.lua` — поиск Faithful-текстур и ленивая загрузка Nautilus-моделей.
- `tools/upload_assets.py` — первоначальная публикация PNG/GLB (не запускать повторно для уже загруженной библиотеки).
- `tools/sync_asset_registry.py` — скачивание опубликованных JSON, создание полного реестра и runtime-каталогов Approved-only.
- `configure_upload.bat` — повторный запуск одноразовой настройки ключа и владельца (обычно не нужен: `upload_assets.bat` вызывает мастер сам при первом запуске).
- `tools/build_place.py` — сборка `.rbxlx` из текущих исходников.
- `tools/validate_project.py` — локальная проверка XML/структуры/source equality.
- `.env` — ваш секретный ключ; не передавайте его и не добавляйте в Git.

## Папки ассетов

Проверка содержимого предыдущего архива дала **1 823 PNG → 1 774 уникальных изображения** и **152 GLB ID → 142 уникальных файла модели**. Совпадающие PNG и одинаковые GLB автоматически используют общий загруженный asset ID. Итого ожидается около **1 916 публикаций**, а не 1 975 ручных записей.

`Assets/Models/Nautilus/` — GLB модели.

`Assets/Textures/{Blocks,Items,ItemIcons,UI,Fonts,Particles,Entities}/` — PNG по категориям.

Новый ZIP намеренно содержит **только папки-шаблоны и код**, а не повторную копию тяжёлых моделей и текстур из предыдущего архива. Просто перенесите в них файлы из прошлого ZIP.

## Реестр и проверка применения ассетов

`sync_asset_registry.bat` генерирует `Asset_Registry.csv`, `Block_Generation_Map.csv`, `Model_Usage_Map.csv`, `Item_Usage_Map.csv`, `Asset_System_Usage_Map.csv` и отчёт. В `Model_Usage_Map.csv` критический недостающий GLB отмечается `CriticalMissing=Yes`; в остальных случаях используется одобренный Faithful fallback или модель остаётся только в каталоге/галерее. См. `docs/ASSET_REGISTRY_AND_WORLDGEN_RU.md`.

## Проверка

```bat
scan_assets.bat
```

Это dry-run: он только проверяет файлы, считает уникальные PNG/GLB и ничего не отправляет в Roblox. Реальная загрузка запускается кнопкой `upload_assets.bat`.


## Последняя итерация управления и визуала

- Размер клетки: 3.1 studs; стандартный аватар занимает примерно 1.8–2 клетки.
- Аватар поворачивается за курсором; ЛКМ по пустой области задаёт точку горизонтального перемещения.
- Инвентарь: `SELECT` назначает блок в выбранный слот; `EQUIP` меняет экипировку и подтверждается уведомлением.
- UI использует адаптивный UIScale с учётом разрешения.
- `[V] FREE CAM` / `V`: свободная камера; WASD — панорамирование, Q/E — глубина, колесо — зум, LeftShift — ускорение.
- Добавлены базовые ColorCorrection/Bloom и Pixelated resampling для ImageLabel/ImageButton. Полноэкранный пользовательский pixel shader Roblox не предоставляет.
- Прозрачность факелов, лиан, травы и листвы берётся из альфа-канала PNG; отдельный alpha PNG не нужен при сохранённом PNG alpha/tRNS.
- Детали: `docs/VISUAL_SCALE_ALPHA_UI_CAMERA_RU.md`.
