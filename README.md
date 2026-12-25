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

The `@symbol` and `#symbol` suffix is passed to the editor exactly as written,
matching Sublime Text notation.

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
| `args`       | `{ '{file}{suffix}' }`                | Arguments, support `{file}`, `{line}`, `{column}`, `{suffix}` |
| `extensions` | `js`, `ts`, `tsx`, `json`, `md`, ...  | Extensions without a dot, case-sensitive |
| `scheme`     | `open-in-editor`                      | Internal URI scheme, no need to change |

Ready-made argument sets:

| Editor     | `command` | `args`                                  |
| ---------- | --------- | --------------------------------------- |
| Sublime    | `subl`    | `{ '{file}{suffix}' }`                  |
| VS Code    | `code`    | `{ '--goto', '{file}:{line}:{column}' }` |
| Cursor     | `cursor`  | `{ '--goto', '{file}:{line}:{column}' }` |
| Zed        | `zed`     | `{ '{file}:{line}:{column}' }`          |
| JetBrains  | `idea`    | `{ '--line', '{line}', '{file}' }`      |
| Neovim     | `nvim`    | `{ '+call cursor({line},{column})', '{file}' }` |

`{suffix}` expands to `:line:column` for line links and to `@symbol` or
`#symbol`, whichever was clicked, for symbol links. Use it for editors that
understand this notation; for editors that support only line and column, keep
`{file}:{line}:{column}` and symbol links will open at line 1.

Paths are resolved as follows:

- absolute paths are used as is;
- `~/...` expands to the home directory;
- relative paths are resolved against the pane's current directory if WezTerm knows it, otherwise against the home directory;
- the `file://` prefix is stripped and percent-encoding is decoded;
- line and column are optional and default to `1:1`.

## How it works

The module prepends a rule to `config.hyperlink_rules`, so it takes precedence
over the built-in URL rules. Links are encoded with the internal `open-in-editor:`
scheme with the clicked text, including any `:line:column` or `@symbol` /
`#symbol` suffix, passed through verbatim. The `open-uri` event handler
intercepts such URIs, assembles the command and launches the editor via
`background_child_process`.

A plain left click in WezTerm opens the link under the cursor. If you changed
that behavior in `mouse_bindings`, bind `OpenLinkAtMouseCursor` to the desired
click.

## Verification

From the repository directory:

```sh
wezterm --config-file test/run.lua show-keys --lua >/dev/null
```

The test checks path parsing, normalization, arguments and rule loading.

## Limitations

- Links are matched only for the listed extensions.
- Symbol names are limited to identifier-like text: letters, digits, `_`, `$`,
  `-`, and `.` separators between segments.
- Stack traces with URLs (`http://...`) are not intercepted: wezterm's default behavior applies to them.
- Line and column are extracted only from the `:digits[:digits]` suffix; the `file.ts(12,5)` format is not supported.
