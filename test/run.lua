local wezterm = require 'wezterm'

local module = dofile('./init.lua')
local internal = module._internal

local function assert_equal(actual, expected, label)
  if actual ~= expected then
    error(string.format('%s: expected %q, got %q', label, tostring(expected), tostring(actual)))
  end
end

local target = internal.parse_target('/home/me/app/main.ts:12:5')
assert_equal(target.path, '/home/me/app/main.ts', 'absolute path')
assert_equal(target.line, 12, 'line')
assert_equal(target.column, 5, 'column')

target = internal.parse_target('file:///home/me/my%20app/main.ts')
assert_equal(target.path, '/home/me/my app/main.ts', 'decoded file URL')
assert_equal(target.line, 1, 'default line')
assert_equal(target.column, 1, 'default column')

target = internal.parse_target('src/main.ts:7')
assert_equal(target.path, 'src/main.ts', 'relative path')
assert_equal(target.line, 7, 'relative line')

target = internal.parse_target('src/handler.ts@handleClick')
assert_equal(target.path, 'src/handler.ts', 'symbol path')
assert_equal(target.symbol, 'handleClick', 'symbol')
assert_equal(target.separator, '@', 'symbol separator')
assert_equal(target.line, 1, 'symbol default line')

target = internal.parse_target('src/handler.ts#Class.method')
assert_equal(target.path, 'src/handler.ts', 'hash symbol path')
assert_equal(target.symbol, 'Class.method', 'dotted symbol')
assert_equal(target.separator, '#', 'hash separator')

target = internal.parse_target('/home/me/node_modules/@scope/main.ts')
assert_equal(target.path, '/home/me/node_modules/@scope/main.ts', 'at sign in path')
assert_equal(target.symbol, nil, 'no symbol from path at sign')

assert_equal(
  internal.resolve_path('src/main.ts', '/home/me/app'),
  '/home/me/app/src/main.ts',
  'resolve relative'
)
assert_equal(
  internal.resolve_path('./src/../lib/main.ts', '/home/me/app'),
  '/home/me/app/lib/main.ts',
  'normalize path'
)
assert_equal(
  internal.resolve_path('~/app/main.ts', '/tmp'),
  wezterm.home_dir .. '/app/main.ts',
  'expand home'
)

local args = internal.expand_arguments(
  { '--goto', '{file}:{line}:{column}', '{unknown}' },
  { file = '/x/y.ts', line = 3, column = 4 }
)
assert_equal(args[1], '--goto', 'argument 1')
assert_equal(args[2], '/x/y.ts:3:4', 'argument placeholders')
assert_equal(args[3], '{unknown}', 'unknown placeholder is kept')

local position = internal.find_symbol_position('test/fixture.ts', 'handleClick', '@')
assert_equal(position.line, 4, 'symbol declaration line')
assert_equal(position.column, 17, 'symbol declaration column')
position = internal.find_symbol_position('test/fixture.ts', 'handleClick', '#')
assert_equal(position.line, 1, 'hash text search line')
assert_equal(position.column, 4, 'hash text search column')
position = internal.find_symbol_position('test/fixture.ts', 'Consumer.consume', '@')
assert_equal(position.line, 9, 'dotted symbol line')
assert_equal(position.column, 3, 'dotted symbol column')
assert_equal(internal.find_symbol_position('test/fixture.ts', 'missing', '@'), nil, 'missing symbol')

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
    return { scheme = 'file', file_path = '/home/me/app' }
  end,
}
module.handle_uri(nil, fake_pane, 'open-in-editor:src/main.ts:7:2', settings)
assert_equal(captured[1], 'subl', 'editor command')
assert_equal(captured[2], '/home/me/app/src/main.ts:7:2', 'opened file')
module.handle_uri(nil, fake_pane, 'open-in-editor:src/handler.ts@handleClick', settings)
assert_equal(captured[2], '/home/me/app/src/handler.ts:1:1', 'missing symbol fallback')
local fixture_pane = {
  get_current_working_dir = function()
    return { scheme = 'file', file_path = '.' }
  end,
}
module.handle_uri(nil, fixture_pane, 'open-in-editor:test/fixture.ts@handleClick', settings)
assert_equal(captured[2], 'test/fixture.ts:4:17', 'opened symbol declaration')
module.handle_uri(nil, fixture_pane, 'open-in-editor:test/fixture.ts#handleClick', settings)
assert_equal(captured[2], 'test/fixture.ts:1:4', 'opened text match')
wezterm.background_child_process = original_spawn
assert_equal(
  module.handle_uri(nil, fake_pane, 'https://example.com', settings),
  nil,
  'foreign URI is ignored'
)

wezterm.log_info('open-in-editor: tests passed')
return config
