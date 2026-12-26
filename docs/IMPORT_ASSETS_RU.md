# Импорт ассетов

Используйте новый автоматический workflow из [ASSETS_AUTOMATION_RU.md](ASSETS_AUTOMATION_RU.md). Не заполняйте старые CSV и не копируйте ID вручную.


## Дополнение существующей базы ассетов

Для новых файлов используйте `add_assets.bat`. Он поддерживает как обычные папки `Assets/Textures` и `Assets/Models/Nautilus`, так и ZIP внутри `Assets/` с любой дополнительной вложенной директорией.

- Архив распаковывается в локальный `Assets/.archive_cache/`.
- Повторная загрузка тех же файлов не создаёт дубликаты: используется SHA-256 и существующий `data/upload_state.json`.
- После загрузки обновляются JSON/Lua-реестры и `WorldAssetPools.lua`.
- Новые имена и Roblox ID записываются отдельно в `data/Added_Assets.txt`.

Для проверки структуры после добавления запускайте `validate_project.bat` или `python tools/validate_project.py`. Валидатор также умеет находить ассеты внутри ZIP-кеша.
