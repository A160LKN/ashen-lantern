# Сборка и запуск

Нужны Godot **4.7.2** (обычная сборка, [официальные файлы](https://github.com/godotengine/godot/releases/tag/4.7.2-stable)), его шаблоны экспорта и Node 24+. Контрольные суммы закреплены в `.github/workflows/game.yml`.

Ниже `godot` — путь к `Godot_v4.7.2-stable_win64_console.exe`. Команды выполняются в корне репозитория.

| Что | Команда |
| --- | --- |
| Проверить контент и слои | `node tools/validate_content.mjs` |
| Первый импорт | `godot --headless --path game --import` |
| Тесты (Git Bash) | `GODOT=путь bash game/tools/test.sh` |
| Баланс боёв (Git Bash) | `GODOT=путь bash game/tools/balance.sh` |
| Запустить | `godot --path game` |
| Все маршруты бота сразу (Git Bash) | `GODOT=путь bash game/tools/routes.sh` |
| Дымовая проверка | `godot --headless --path game -- --smoke` |
| Снимок | `godot --path game --resolution 1280x720 -- --scene=room --shot=C:/temp/room.png` |
| Сборка Windows | `godot --headless --path game --export-release Windows build/windows/AshenLantern.exe` |

При самом первом импорте движок сообщает, что не нашёл файлы `ui.*.translation`: он создаёт их в этот же момент. Повторный запуск проходит без ошибок.
Папка `game/build/windows` должна существовать. Для работы нужны оба файла: `AshenLantern.exe` и `AshenLantern.pck`.
Программа не подписана, поэтому Windows SmartScreen может показать предупреждение.

## Откат

`git switch --detach <тег>`: `legacy/web-main-2026-12`, `legacy/web-soulslike-2026-12`, `gate-1-audit` и следующие гейты.
