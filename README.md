# wezterm-open-in-editor

Делает пути вида `file:line:column` кликабельными в [WezTerm](https://wezterm.org)
и открывает их в редакторе. Рассчитано на стектрейсы JavaScript, вывод
компиляторов и тестов.

Поддерживаются:

```
at Module.createConsumer (file:///home/me/app/kafka-consume.ts:44:9)
src/handler.ts:31:17
src/handler.ts
relative/path.ts:1:2
~/Dev/app/index.js:10
```

Кавычки и обратные кавычки вокруг пути не включаются в ссылку:
`` `src/handler.ts:31:17` `` открывает `src/handler.ts`.

## Установка

Скопируйте репозиторий или создайте симлинк в каталоге конфигурации WezTerm:

```sh
ln -sfn ~/Dev/wezterm-open-in-editor/init.lua \
  ~/.config/wezterm/wezterm-open-in-editor.lua
```

Подключите модуль в `~/.config/wezterm/wezterm.lua`:

```lua
local open_in_editor = require 'wezterm-open-in-editor'
open_in_editor.apply(config)
```

Перезапустите WezTerm или перезагрузите конфигурацию.

## Настройка

`apply(config, options)` принимает необязательную таблицу:

```lua
open_in_editor.apply(config, {
  command = 'subl',
  args = { '{file}:{line}:{column}' },
  extensions = { 'ts', 'tsx', 'js', 'jsx' },
})
```

| Параметр     | По умолчанию                          | Назначение |
| ------------ | ------------------------------------- | ---------- |
| `command`    | `subl`                                | Исполняемый файл редактора |
| `args`       | `{ '{file}:{line}:{column}' }`        | Аргументы, поддерживают `{file}`, `{line}`, `{column}` |
| `extensions` | `js`, `ts`, `tsx`, `json`, `md`, ...  | Расширения без точки, регистр важен |
| `scheme`     | `open-in-editor`                      | Внутренняя схема URI, менять не нужно |

Готовые наборы аргументов:

| Редактор   | `command` | `args`                                  |
| ---------- | --------- | --------------------------------------- |
| Sublime    | `subl`    | `{ '{file}:{line}:{column}' }`          |
| VS Code    | `code`    | `{ '--goto', '{file}:{line}:{column}' }` |
| Cursor     | `cursor`  | `{ '--goto', '{file}:{line}:{column}' }` |
| Zed        | `zed`     | `{ '{file}:{line}:{column}' }`          |
| JetBrains  | `idea`    | `{ '--line', '{line}', '{file}' }`      |
| Neovim     | `nvim`    | `{ '+call cursor({line},{column})', '{file}' }` |

Пути разрешаются так:

- абсолютные пути используются как есть;
- `~/...` раскрывается в домашний каталог;
- относительные пути считаются от текущего каталога панели, если WezTerm его знает, иначе от домашнего каталога;
- префикс `file://` отбрасывается, процентное кодирование раскрывается;
- строка и столбец необязательны, по умолчанию `1:1`.

## Как это работает

Модуль добавляет правило в начало `config.hyperlink_rules`, поэтому оно
срабатывает раньше встроенных правил для URL. Ссылка кодируется внутренней
схемой `open-in-editor:`. Событие `open-uri` перехватывает такие URI,
собирает команду и запускает редактор через `background_child_process`.

Стандартный левый клик в WezTerm открывает ссылку под курсором. Если в
`mouse_bindings` это поведение изменено, привяжите `OpenLinkAtMouseCursor`
к нужному клику.

## Проверка

Из каталога репозитория:

```sh
wezterm --config-file test/run.lua show-keys --lua >/dev/null
```

Тест проверяет разбор путей, нормализацию, аргументы и загрузку правила.

## Ограничения

- Ссылки ищутся только среди перечисленных расширений.
- Стекстексты с URL (`http://...`) не перехватываются: для них остаётся
  стандартное поведение WezTerm.
- Строка и столбец извлекаются только из суффикса `:digits[:digits]`;
  формат `file.ts(12,5)` не поддерживается.
