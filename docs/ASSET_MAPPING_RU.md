# Сопоставление ассетов

## Модели

`Assets/Models/Nautilus/{model_id}.glb` загружается как Roblox `Model` asset. После получения numeric ID он попадает в `UploadedAssetIds.Models.Nautilus[model_id]`. `AssetResolver:GetNautilusModel()` по первому запросу вызывает `AssetService:LoadAssetAsync(id)`, кеширует полученную Model в `ReplicatedStorage.AssetLibrary.Models.Nautilus` и возвращает её для рендера клетки.

Имена моделей должны совпадать с block ID из `AssetManifest.NautilusModels`: например, `oak_leaves.glb` → `oak_leaves`.

## Текстуры

| Папка | Таблица в `UploadedAssetIds.lua` | Назначение |
|---|---|---|
| `Assets/Textures/Blocks` | `Textures.Blocks` | Faithful блоки/стены/куб-fallback |
| `Assets/Textures/Items` | `Textures.Items` | Предметы и иконки-fallback |
| `Assets/Textures/ItemIcons` | `Textures.ItemIcons` | Иконки инвентаря |
| `Assets/Textures/UI` | `Textures.UI` | GUI |
| `Assets/Textures/Fonts` | `Textures.UI.font_{name}` | Bitmap font atlas как Image asset |
| `Assets/Textures/Particles` | `Textures.Particles` | Частицы/эффекты |
| `Assets/Textures/Entities` | `Textures.Entities` | Спрайты врагов |

Ключ PNG — имя файла без расширения. Дубликаты байт по SHA-256 загружаются один раз и могут иметь несколько ключей.
