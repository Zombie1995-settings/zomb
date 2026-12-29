# Настройка micro в Windows

Все файлы micro находятся в этой папке.

| Файл | Назначение |
| --- | --- |
| `settings.json` | Настройки редактора |
| `bindings.json` | Сочетания клавиш |
| `plug\wrapkeys\wrapkeys.lua` | Перенос строк и мультивыделение |
| `colorschemes\dark-modern.micro` | Палитра VS Code Dark Modern. Фон задаёт терминал |
| `colorschemes\editor-dark.micro` | Яркая тема для режима 16 цветов |
| `syntax` | Общие и отдельные правила подсветки JavaScript и TypeScript |
| `plug\jscheck` | Проверка кода при сохранении и по команде |

Для точной передачи цветов Dark Modern нужна переменная `MICRO_TRUECOLOR=1`.
Файл `.psmux.conf` задаёт её для новых панелей psmux.

## Проверка JavaScript и TypeScript

Для проверки нужны Node.js и TypeScript. Плагин загружает TypeScript из
`%APPDATA%\npm\node_modules\typescript`.

Сохрани файл. Плагин проверит синтаксис и подчеркнёт проблемный фрагмент.
Красная отметка на поле означает ошибку. Жёлтая отметка означает предупреждение.
Перемести курсор на отмеченную строку, чтобы прочитать сообщение.

Для TypeScript плагин также проверяет типы с учётом `tsconfig.json`.
Для JavaScript включи `checkJs` в конфигурации проекта или добавь
`// @ts-check` в начало файла, если нужна проверка типов.

Для ручной проверки сохрани файл и нажми Ctrl+E.
Введи одну из команд и нажми Enter.

- `jscheck` повторяет проверку сохранённого файла.
- `jseslint` дополнительно запускает ESLint из зависимостей проекта.
  Используй эту команду только в доверенных проектах.
  ESLint может выполнять код из конфигурации проекта.

## Подключение папки

Создай одну ссылку типа Junction из `$HOME\.config\micro` на эту папку.
Если ссылка уже ведёт сюда, пропусти этот шаг.

1. Закрой micro.
2. Если в профиле уже есть обычная папка `$HOME\.config\micro`, переименуй её, чтобы сохранить настройки.
3. Открой PowerShell в папке с этим файлом и выполни команды.

```powershell
New-Item -ItemType Directory -Force -Path "$HOME\.config"
New-Item -ItemType Junction -Path "$HOME\.config\micro" -Target $PWD.Path
```

## Проверка

```powershell
Get-Item -LiteralPath "$HOME\.config\micro" | Format-List LinkType, Target
```

Поле `LinkType` должно содержать `Junction`.
Поле `Target` должно указывать на папку `micro` в репозитории.
