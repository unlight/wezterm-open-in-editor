# wezterm-open-in-editor

Makes paths like `file:line:column`, `file@symbol` and `file#symbol` clickable
in [WezTerm](https://wezterm.org) and opens them in your editor. Aimed at
JavaScript stack traces, compiler and test output.

Supported:

```
at Module.createConsumer (file:///home/me/app/kafka-consume.ts:44:9)
src/handler.ts:31:17
src/handler.ts
src/handler.ts@handleClick
src/handler.ts#handleClick
relative/path.ts:1:2
~/app/index.js:10
```

Symbol links are resolved to a position in the file: `@name` searches for the
declaration of `name`, `#text` jumps to the first literal match, and when
nothing matches the file opens at line 1. The resolved position is passed to
the editor as `file:line:column`.

Quotes and backticks around a path are not included in the link:
`` `src/handler.ts:31:17` `` opens `src/handler.ts`.

## Installation

Clone the repository into your WezTerm configuration directory:

```sh
git clone https://github.com/unlight/wezterm-open-in-editor.git \
  ~/.config/wezterm/wezterm-open-in-editor
```

If you put the repository somewhere else, symlink its `init.lua` to
`~/.config/wezterm/wezterm-open-in-editor.lua`.

Require the module in `~/.config/wezterm/wezterm.lua`:

```lua
local open_in_editor = require 'wezterm-open-in-editor'
open_in_editor.apply(config)
```

Restart WezTerm or reload the configuration.

## Configuration

`apply(config, options)` accepts an optional table:

```lua
open_in_editor.apply(config, {
  command = 'subl',
  args = { '{file}:{line}:{column}' },
  extensions = { 'ts', 'tsx', 'js', 'jsx' },
})
```

| Option       | Default                               | Purpose |
| ------------ | ------------------------------------- | ------- |
| `command`    | `subl`                                | Editor executable |
| `args`       | `{ '{file}:{line}:{column}' }`        | Arguments, support `{file}`, `{line}`, `{column}` |
| `extensions` | `js`, `ts`, `tsx`, `json`, `md`, ...  | Extensions without a dot, case-sensitive |
| `scheme`     | `open-in-editor`                      | Internal URI scheme, no need to change |

Ready-made argument sets:

| Editor     | `command` | `args`                                  |
| ---------- | --------- | --------------------------------------- |
| Sublime    | `subl`    | `{ '{file}:{line}:{column}' }`          |
| VS Code    | `code`    | `{ '--goto', '{file}:{line}:{column}' }` |
| Cursor     | `cursor`  | `{ '--goto', '{file}:{line}:{column}' }` |
| Zed        | `zed`     | `{ '{file}:{line}:{column}' }`          |
| JetBrains  | `idea`    | `{ '--line', '{line}', '{file}' }`      |
| Neovim     | `nvim`    | `{ '+call cursor({line},{column})', '{file}' }` |

Paths are resolved as follows:

- absolute paths are used as is;
- `~/...` expands to the home directory;
- relative paths are resolved against the pane's current directory if WezTerm knows it, otherwise against the home directory;
- the `file://` prefix is stripped and percent-encoding is decoded;
- line and column are optional and default to `1:1`.

## How it works

The module prepends a rule to `config.hyperlink_rules`, so it takes precedence
over the built-in URL rules. Links are encoded with the internal `open-in-editor:`
scheme. For symbol links the module scans the file and replaces the suffix with
the found `line:column`, so any editor that understands `file:line:column` opens
at the definition. The `open-uri` event handler intercepts such URIs, assembles
the command and launches the editor via `background_child_process`.

A plain left click in WezTerm opens the link under the cursor. If you changed
that behavior in `mouse_bindings`, bind `OpenLinkAtMouseCursor` to the desired
click.

## Verification

From the repository directory:

```sh
wezterm --config-file test/run.lua show-keys --lua >/dev/null
```

The test checks path parsing, normalization, symbol lookup, arguments and rule
loading.

## Limitations

- Links are matched only for the listed extensions.
- Symbol names are limited to identifier-like text: letters, digits, `_`, `$`,
  `-`, and `.` separators between segments.
- Symbol lookup is a text scan rather than the editor's symbol index: `@name`
  matches the last dotted segment as a whole word and prefers declaration
  lines, `#text` takes the first literal match.
- Stack traces with URLs (`http://...`) are not intercepted: wezterm's default behavior applies to them.
- Line and column are extracted only from the `:digits[:digits]` suffix; the `file.ts(12,5)` format is not supported.
