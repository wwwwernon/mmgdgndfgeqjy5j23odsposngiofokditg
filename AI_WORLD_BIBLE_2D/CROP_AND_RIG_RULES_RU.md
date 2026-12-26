# Нарезка, IDs и простые риги

IDs lowercase snake_case: block_verdant_topsoil_001, ore_lumen_crystal_001, flora_giant_fern_001, mob_root_mite_001, boss_root_colossus_001, bg_verdant_far_001. Не менять ID между sheet, crop и игрой.

Manifest JSON для листа содержит sheet_id, sheet_file, canvas, grid, camera, items[]. Для каждого item: asset_id, category, row, column, crop{x,y,width,height}, biome. Координаты обязаны соответствовать реальному изображению. Если генератор не способен указать индивидуальные crop, использовать строгую равномерную сетку без случайных сдвигов.

Нарезка: вырезать по manifest; сохранять RGBA; удалять только ровный фон, не стирать полупрозрачные края; добавлять 8–16 px padding; pivot блока — центр нижней грани, растения/prop — нижняя точка контакта, летающего моба — центр корпуса; не обрезать листья/крылья/хвосты; проверять белый ореол; не растягивать X/Y независимо.

Простые риги:
- моб: 3–7 частей, простой поворот/сдвиг; если делить невыгодно — один спрайт с 4–6 кадрами;
- NPC: 4–8 частей, idle/walk/use tool/hurt;
- босс: 6–14 частей, pivot/parent/z_order/angle_min/max в manifest; атаки — поворот/смещение частей и смена спрайта.
Не делать skinning, IK, facial rig и сложную деформацию. Хитбоксы задаются отдельно логикой игры, не прозрачностью спрайта.

Папки: backgrounds/<biome>/<far|mid|near>/; bosses/<boss_id>/; mobs/<biome>/; blocks/<terrain|walls|ores|flora|props>/; structures/<biome>/; sheets/; manifests/; previews/.