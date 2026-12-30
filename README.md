# zomb

zomb — терминальная среда для Windows. Она открывает Alacritty и подключается к сессии `main` на сервере psmux с именем `zomb`. Если сессии нет, psmux создаёт её. В одной рабочей области можно редактировать файлы, просматривать каталоги и работать с Git.

## Быстрый старт

### Установка через Chocolatey

На Windows x64 с установленным Chocolatey выполните в PowerShell нужную команду.

| Действие | Команда |
| --- | --- |
| Установить | `choco install zomb -y` |
| Обновить | `choco upgrade zomb -y` |
| Удалить | `choco uninstall zomb -y` |

[Пакет zomb](https://community.chocolatey.org/packages/zomb) устанавливается для пользователя, который запускает Chocolatey. После установки откройте новое окно терминала и выполните `zomb`. Также можно открыть папку через пункт `zomb` в контекстном меню Проводника.

Перед обновлением или удалением закройте zomb и завершите его сессии. При обновлении пакет сохраняет настройки. При удалении он переносит их в папку `%LOCALAPPDATA%\Programs\zomb\configs-<идентификатор>`.

### Подготовка исходников

Установите Git, Rust с Cargo и инструменты сборки MSVC с Windows SDK. Для значков установите шрифт CaskaydiaCove Nerd Font Mono. Текущий профиль использует Windows, cmd.exe и psmux. Сборки для Linux и macOS пока нет.

```sh
git clone --recurse-submodules https://github.com/Zombie1995-settings/zomb.git
cd zomb
```

Если вы уже клонировали проект без модулей, выполните `git submodule update --init --recursive` из корня проекта.

### Подготовка автономной сборки Windows x64

Для запуска готового комплекта не нужны отдельные установки Git, Python, Node.js или npm. Скопируйте всю папку `dist/zomb`. Для поиска через `fze` установите и запустите Everything. Остальные функции работают без индекса Everything.

Для сборки из исходников подготовьте зависимости в корне проекта.

1. Поместите `micro.exe`, `lazygit.exe`, `fzf.exe` и `node.exe` в `vendor/bin`. Для этой сборки использован Node.js 24.16.0 x64.
2. Распакуйте [MinGit 2.56.1.2 x64](https://github.com/git-for-windows/git/releases/download/v2.56.1.windows.2/MinGit-2.56.1.2-64-bit.zip) в `vendor/bin/git`. SHA-256 архива — `e9a9cad9be796c049d2bf709aadb728d85615011675b8e0c67548bda66f30d28`. Проверьте наличие `cmd/git.exe` и `usr/bin/cp.exe` внутри этой папки.
3. Выполните `npm ci --prefix tools/js --ignore-scripts`. Версии Prettier, TypeScript и ESLint фиксирует `tools/js/package-lock.json`.
4. Выполните сборку.

```sh
cargo xtask dist
dist/zomb/zomb.exe
```

Запускайте `zomb.exe` из папки с остальными файлами сборки. Лаунчер записывает конфигурацию Alacritty в `runtime` рядом с собой. Нужны права записи в эту папку.

| Команда | Результат |
| --- | --- |
| `cargo xtask dist` | Сборка Release в `dist/zomb` |
| `cargo xtask build` | Сборка Debug в той же папке |
| `cargo xtask run` | Сборка Debug и запуск |

Перед повторной сборкой сохраните работу и закройте процессы этой сборки. Windows может заблокировать замену запущенных файлов. Команда `run` заменяет Release на Debug. Сборка копирует настройки из [configs](configs) поверх файлов в `dist/zomb/configs`. Вносите постоянные изменения в исходные конфиги.

## Установка в Проводнике Windows

Выполните `cargo xtask install` из корня проекта. Команда собирает Release в `dist/zomb` и добавляет пункт **zomb** для текущего пользователя. Оставьте папку сборки на месте. Команда `cargo xtask dist` по-прежнему создаёт переносимую сборку без регистрации.

Если сборка уже есть, откройте её папку и выполните `.\zomb.exe --install`. Повторите команду после перемещения папки.

Щёлкните правой кнопкой мыши по папке или по свободному месту внутри неё. В Windows 11 откройте «Показать дополнительные параметры». Выберите **zomb**. Откроется отдельная сессия в выбранной папке. Обычный запуск по-прежнему открывает `main`.

Чтобы убрать оба пункта меню, выполните `.\zomb.exe --uninstall` из папки сборки. Команда сохраняет файлы и настройки.

## Поиск файлов и папок

Выполните `fze` в панели zomb. Для поиска нужен запущенный Everything. Утилиты fzf и ES входят в комплект. Команда показывает до 500 результатов и ставит часто открываемые объекты в начало списка. Нажмите Enter, чтобы открыть файл в Windows или папку в micro с боковой панелью broot. Нажмите Esc для отмены. См. [примеры запросов и установку зависимостей](tools/fze/README.md).

В broot нажмите **Ctrl+O**, чтобы открыть файл в приложении по умолчанию и оставить broot открытым. **Enter** открывает текстовый файл в micro.

## Панели и вкладки

В каждом окне есть одна правая и одна нижняя панель. Каждая хранит свои вкладки. Например, откройте broot через **Ctrl+Shift+E**, затем нажмите **Ctrl+B**, отпустите клавиши и нажмите **i**. В той же панели откроется lazygit. Нажмите **Ctrl+Shift+E**, чтобы вернуться к работающему broot.

| Клавиши | Действие |
| --- | --- |
| Ctrl+Shift+5 | Создать колонку с оболочкой |
| Ctrl+Shift+E | Открыть broot справа |
| Ctrl+J | Открыть cmd снизу |
| Ctrl+B, затем i | Открыть lazygit справа |
| Ctrl+B, затем u | Открыть lazygit снизу |
| Ctrl+B, затем v | Создать колонку с micro |
| Ctrl+E | Скрыть видимые панели. Если панели скрыты, передать клавиши активной программе |

Повторное сочетание для активной программы в фокусе скрывает панель. Скрытие и смена вкладки сохраняют процессы. Закрытие вкладки завершает её процесс.

### Свои команды

В [configs/psmux.conf](configs/psmux.conf) задайте команду и привяжите её к клавишам. Используйте в имени латинские буквы, цифры, дефис и подчёркивание.

```tmux
set -g @program-history "git log --oneline"
bind-key M-i pane-action side:history
bind-key M-u pane-action bottom:history
bind-key M-v pane-action split:history
```

После Ctrl+B нажмите Alt+I, Alt+U или Alt+V. Действия `side` и `bottom` выбирают вкладку по имени программы в соответствующей панели. Действие `split` всегда запускает новый процесс. Для прямого сочетания без префикса используйте `bind-key -n`. Часть клавиш преобразует [Alacritty](configs/alacritty.toml). Например, Ctrl+Shift+E передаётся как `C-M-S-F10`.

## Исходники и сборка компонентов

В [src](src) находится лаунчер. В [xtask](xtask) находится код сборки. Файл [.gitmodules](.gitmodules) задаёт адреса форков. Основной репозиторий фиксирует коммит каждого модуля.

| Модуль | Назначение | Сборка |
| --- | --- | --- |
| [psmux](https://github.com/Zombie1995-settings/psmux) | Окна, панели, вкладки и горячие клавиши | Cargo. Копия psmux.exe доступна как tmux.exe |
| [Alacritty](https://github.com/Zombie1995-settings/alacritty) | Окно терминала, фон и ввод | Cargo |
| [broot](https://github.com/Zombie1995-settings/broot) | Дерево каталогов и открытие файлов в micro | Cargo |
| [micro](https://github.com/Zombie1995-settings/micro) | Редактор с [настройками и плагинами](configs/micro) | Отдельная сборка Go или готовый файл |

### Сборка micro из форка

Установите Go. Создайте каталог `vendor/bin` в корне zomb. Выполните команды из корня проекта.

```sh
cd components/micro
go generate ./runtime
go build -trimpath -o ../../vendor/bin/micro.exe ./cmd/micro
cd ../..
cargo xtask dist
```

После обновления исходников micro повторите эти команды. Сам xtask только копирует готовый файл. Broot запускает micro и tmux из папки сборки. Лаунчер ставит эту папку и каталог MinGit перед системным PATH. Команды пользователя по-прежнему могут запускать внешние программы. Плагины micro используют встроенный Node.js и пакеты из `js/node_modules`. Конфигурации проектов могут требовать свои плагины. Команда Ctrl+O и выбор файла в fze используют файловые ассоциации Windows.

## Обновление и разработка

Перед обновлением сохраните локальные изменения в каждом модуле. Проверьте состояние командой `git status` из корня.

```sh
git pull --ff-only
git submodule sync --recursive
git submodule update --init --recursive
git submodule status
```

После обновления Git может оставить модуль в состоянии detached HEAD. Перед правками выберите рабочую ветку или создайте новую. Пример для psmux с новой веткой и новым коммитом приведён ниже.

```sh
git -C components/psmux switch -c my-panel-change
# Измените файл и проверьте разницу.
git -C components/psmux diff
git -C components/psmux add src/pane_action.rs
git -C components/psmux commit -m "Update panel actions"
git -C components/psmux push -u origin my-panel-change
git add components/psmux
git commit -m "Update psmux revision"
git push origin main
```

Сначала опубликуйте коммиты компонентов в их форках. Затем опубликуйте ссылку на них в zomb. Иначе у других пользователей не получится скачать зафиксированные версии.

## Публикация пакета в Chocolatey

Выполняйте команды в PowerShell из корня проекта. Для публикации нужны права на пакет [zomb](https://community.chocolatey.org/packages/zomb) и API-ключ вашей учётной записи Chocolatey.

### Подготовка релиза

1. Выберите новую версию. В примере ниже используется `0.1.1`. Замените её на номер релиза.
2. Обновите `[package].version` в [Cargo.toml](Cargo.toml). Подготовьте [автономную сборку Windows x64](#подготовка-автономной-сборки-windows-x64).
3. Подготовьте ZIP-архив для публикации. Включите лицензии компонентов и `THIRD-PARTY.txt`. Поместите `zomb.exe` и остальные файлы сборки в корень архива. Сохраните архив в `dist/publish`.
4. Опубликуйте [релиз на GitHub](https://github.com/Zombie1995-settings/zomb/releases) с тегом `v0.1.1`. Прикрепите к нему `zomb-0.1.1-windows-x64.zip`.
5. Получите SHA-256 того же архива.

```powershell
$version = '0.1.1'
$zip = "dist/publish/zomb-$version-windows-x64.zip"
(Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash
```

6. В [zomb.nuspec](packaging/chocolatey/zomb.nuspec) укажите версию без префикса `v` в `<version>`. Обновите ссылку на тег в `<releaseNotes>`.
7. В [chocolateyinstall.ps1](packaging/chocolatey/tools/chocolateyinstall.ps1) укажите прямую ссылку на ZIP в `url64bit`. Обновите версию в теге и в имени файла. Скопируйте SHA-256 в `checksum64`.

### Сборка и отправка

При первой публикации на этом компьютере сохраните API-ключ для сервера Chocolatey. Пропустите этот шаг, если ключ уже настроен. Не добавляйте ключ в репозиторий.

```powershell
choco apikey add -s "https://push.chocolatey.org/" -k="YOUR_API_KEY"
```

В том же окне PowerShell соберите пакет. Отправляйте его только после успешной сборки.

```powershell
New-Item -ItemType Directory -Force -Path dist/publish | Out-Null
choco pack packaging/chocolatey/zomb.nuspec --outputdirectory dist/publish
if ($LASTEXITCODE -ne 0) { throw 'Не удалось собрать пакет zomb.' }
choco push "dist/publish/zomb.$version.nupkg" --source https://push.chocolatey.org/
```

### Повторная отправка при модерации

Проверьте почту и статус на [странице пакета](https://community.chocolatey.org/packages/zomb). Откройте нужную версию.

- При статусе **Waiting for Maintainer to take corrective action** откройте журнал по ссылке из письма. Исправьте ошибку в пакете. Пока версия на модерации, сохраните её номер в `$version` и `<version>`. Повторите `choco pack` и `choco push`.
- Если произошёл временный сбой сервера проверки, запросите повторную проверку в разделе Review на странице версии.
- Для ответа модератору используйте **Add to Review Comments**. Модератор не получит ответ на письмо или комментарий в Gist.
- После статуса **Approved** выпускайте изменения под новым номером версии.

Подробнее см. [правила модерации Chocolatey](https://docs.chocolatey.org/en-us/community-repository/moderation/).
