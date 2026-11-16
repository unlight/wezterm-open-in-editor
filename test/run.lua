local wezterm = require 'wezterm'

local module = dofile('./init.lua')
local internal = module._internal

local function assert_equal(actual, expected, label)
  if actual ~= expected then
    error(string.format('%s: expected %q, got %q', label, tostring(expected), tostring(actual)))
  end
end

local target = internal.parse_target('/home/roman/app/main.ts:12:5')
assert_equal(target.path, '/home/roman/app/main.ts', 'absolute path')
assert_equal(target.line, 12, 'line')
assert_equal(target.column, 5, 'column')

target = internal.parse_target('file:///home/roman/my%20app/main.ts')
assert_equal(target.path, '/home/roman/my app/main.ts', 'decoded file URL')
assert_equal(target.line, 1, 'default line')
assert_equal(target.column, 1, 'default column')

target = internal.parse_target('src/main.ts:7')
assert_equal(target.path, 'src/main.ts', 'relative path')
assert_equal(target.line, 7, 'relative line')

assert_equal(
  internal.resolve_path('src/main.ts', '/home/roman/app'),
  '/home/roman/app/src/main.ts',
  'resolve relative'
)
assert_equal(
  internal.resolve_path('./src/../lib/main.ts', '/home/roman/app'),
  '/home/roman/app/lib/main.ts',
  'normalize path'
)
assert_equal(
  internal.resolve_path('~/app/main.ts', '/tmp'),
  wezterm.home_dir .. '/app/main.ts',
  'expand home'
)

local args = internal.expand_arguments(
  { '--goto', '{file}:{line}:{column}' },
  '/x/y.ts',
  3,
  4
)
assert_equal(args[1], '--goto', 'argument 1')
assert_equal(args[2], '/x/y.ts:3:4', 'argument placeholders')

assert_equal(internal.build_regex({}), '(?!)', 'empty extensions')

local config = wezterm.config_builder()
local settings = module.apply(config)
assert_equal(
  #config.hyperlink_rules,
  #wezterm.default_hyperlink_rules() + 1,
  'rule count'
)
assert_equal(config.hyperlink_rules[1].format, 'open-in-editor:$0', 'link format')

local captured
local original_spawn = wezterm.background_child_process
wezterm.background_child_process = function(argv) captured = argv end
local fake_pane = {
  get_current_working_dir = function()
    return { scheme = 'file', file_path = '/home/roman/app' }
  end,
}
module.handle_uri(nil, fake_pane, 'open-in-editor:src/main.ts:7:2', settings)
wezterm.background_child_process = original_spawn
assert_equal(captured[1], 'subl', 'editor command')
assert_equal(captured[2], '/home/roman/app/src/main.ts:7:2', 'opened file')
assert_equal(
  module.handle_uri(nil, fake_pane, 'https://example.com', settings),
  nil,
  'foreign URI is ignored'
)

wezterm.log_info('open-in-editor: tests passed')
return config
