-- Clickable file:line:column paths in WezTerm that open in an editor.
local wezterm = require 'wezterm'

local M = {}

local DEFAULT_SETTINGS = {
  command = 'subl',
  args = { '{file}:{line}:{column}' },
  extensions = {
    'js', 'jsx', 'ts', 'tsx', 'mjs', 'cjs', 'json', 'md',
    'py', 'go', 'rs', 'java', 'kt', 'lua', 'sh',
    'css', 'scss', 'html', 'vue', 'svelte',
    'rb', 'php', 'cs', 'c', 'h', 'cpp', 'hpp',
    'yaml', 'yml', 'toml', 'sql',
  },
}

local URI_SCHEME = 'open-in-editor'
local event_registered = false

local PATH_SEGMENT = [[[^\s:`()'"/]+]]
local SYMBOL_REGEX = '[A-Za-z_$][\\w$-]*(?:\\.[A-Za-z_$][\\w$-]*)*'
local SYMBOL_SEGMENT = '^[%a_$][%w_$%-]*$'

local function escape_regex_pattern(value)
  return (value:gsub('[%(%)%.%%%+%-%*%?%[%]%^%$]', '\\%0'))
end

-- Builds a regex matching paths with the configured extensions.
local function build_regex(extensions)
  local alternatives = {}
  for _, extension in ipairs(extensions or {}) do
    local normalized = extension:gsub('^%.', '')
    if normalized ~= '' then
      alternatives[#alternatives + 1] = escape_regex_pattern(normalized)
    end
  end
  if #alternatives == 0 then
    return '(?!)'
  end
  table.sort(alternatives, function(a, b) return #a > #b end)
  return table.concat({
    '(?<![\\w.:/\\-])',
    '(?:file://)?',
    '(?:(?:/|~/|(?:\\.{1,2}/)*)',
    PATH_SEGMENT,
    '(?:/', PATH_SEGMENT, ')*\\.(?:',
    table.concat(alternatives, '|'),
    ')(?![0-9A-Za-z_+~-]))',
    '(?::\\d{1,7}(?!\\d)(?::\\d{1,7}(?!\\d))?|[@#]',
    SYMBOL_REGEX,
    ')?',
  })
end

local function percent_decode(value)
  return (value:gsub('%%(%x%x)', function(hex)
    return string.char(tonumber(hex, 16))
  end))
end

-- Checks that a suffix after "@" or "#" is an identifier-like symbol.
local function is_valid_symbol(value)
  if value == '' or value:sub(1, 1) == '.' or value:sub(-1) == '.' or value:find('%.%.') then
    return false
  end
  for segment in value:gmatch('[^%.]+') do
    if not segment:match(SYMBOL_SEGMENT) then
      return false
    end
  end
  return true
end

-- Parses a URI of the form "path[:line[:column]]" or "path[@#]symbol".
local function parse_target(value)
  local path, line, column, symbol, separator = value, nil, nil, nil, nil
  local symbol_path, parsed_separator, parsed_symbol = value:match('^(.*)([@#])(.+)$')
  if symbol_path and is_valid_symbol(parsed_symbol) then
    path, symbol, separator = symbol_path, parsed_symbol, parsed_separator
  else
    local parsed_path, parsed_line, parsed_column = path:match('^(.*):(%d+):(%d+)$')
    if parsed_path then
      path, line, column = parsed_path, tonumber(parsed_line), tonumber(parsed_column)
    else
      local path_only, line_only = path:match('^(.*):(%d+)$')
      if path_only then
        path, line = path_only, tonumber(line_only)
      end
    end
  end
  if path:sub(1, 7) == 'file://' then
    path = percent_decode(path:sub(8))
  end
  if path == '' then
    return nil
  end
  return {
    path = path,
    line = line or 1,
    column = column or 1,
    symbol = symbol,
    separator = separator,
  }
end

local function normalize_path(path)
  local absolute = path:sub(1, 1) == '/'
  local parts = {}
  for part in path:gmatch('[^/]+') do
    if part == '..' then
      if #parts > 0 and parts[#parts] ~= '..' then
        table.remove(parts)
      elseif not absolute then
        parts[#parts + 1] = '..'
      end
    elseif part ~= '.' then
      parts[#parts + 1] = part
    end
  end
  local joined = table.concat(parts, '/')
  if absolute then
    return '/' .. joined
  end
  return joined
end

local function expand_home(path)
  if path == '~' then
    return wezterm.home_dir
  end
  if path:sub(1, 2) == '~/' then
    return wezterm.home_dir .. path:sub(2)
  end
  return path
end

-- Resolves the path to absolute using the terminal cwd or the home directory.
local function resolve_path(path, cwd)
  local expanded = expand_home(path)
  if expanded:sub(1, 1) ~= '/' then
    local base = cwd
    if not base or base == '' then
      base = wezterm.home_dir
    end
    expanded = base .. '/' .. expanded
  end
  return normalize_path(expanded)
end

local function pane_working_directory(pane)
  local ok, cwd = pcall(function()
    return pane:get_current_working_dir()
  end)
  if not ok or not cwd then
    return nil
  end
  local kind = type(cwd)
  if kind == 'userdata' or kind == 'table' then
    local scheme_ok, scheme = pcall(function() return cwd.scheme end)
    local path_ok, file_path = pcall(function() return cwd.file_path end)
    if scheme_ok and scheme == 'file' and path_ok and file_path then
      return file_path
    end
  end
  local text = tostring(cwd)
  if text:sub(1, 7) == 'file://' then
    return percent_decode(text:sub(8))
  end
  if text:sub(1, 1) == '/' then
    return text
  end
  return nil
end

local DECLARATION_KEYWORDS = {
  'function', 'def', 'class', 'func', 'fn', 'interface', 'type',
  'enum', 'struct', 'trait', 'impl', 'module', 'const', 'let', 'var',
}

-- Checks that a line declares the identifier at the given span.
local function is_declaration(line, start_pos, end_pos)
  local prefix = line:sub(1, start_pos - 1)
  for _, keyword in ipairs(DECLARATION_KEYWORDS) do
    local pattern = '%f[%w_$]' .. keyword .. '%f[^%w_$]%s+[%w_$%.:]*$'
    if prefix:find(pattern) then
      return true
    end
  end
  local rest = line:sub(end_pos + 1)
  if rest:find('^%s*=') then
    return true
  end
  local _, paren_end = rest:find('^%s*%b()')
  return paren_end ~= nil and rest:sub(paren_end + 1):find('{', 1, true) ~= nil
end

local function find_word(line, word, from)
  local position = from or 1
  while true do
    local start_pos, end_pos = line:find(word, position, true)
    if not start_pos then
      return nil
    end
    if not line:sub(start_pos - 1, start_pos - 1):match('[%w_$]')
      and not line:sub(end_pos + 1, end_pos + 1):match('[%w_$]') then
      return start_pos, end_pos
    end
    position = end_pos + 1
  end
end

-- Finds a symbol line: "@" prefers declarations, "#" takes the first literal match.
local function find_symbol_position(file, symbol, separator)
  local handle = io.open(file, 'r')
  if not handle then
    return nil
  end
  local token = symbol:match('([^%.]+)$') or symbol
  local first_match = nil
  local position = nil
  local line_number = 0
  while true do
    local line = handle:read('*l')
    if not line then
      break
    end
    line_number = line_number + 1
    if separator == '#' then
      local start_pos = line:find(symbol, 1, true)
      if start_pos then
        position = { line = line_number, column = start_pos }
        break
      end
    else
      local start_pos, end_pos = find_word(line, token, 1)
      while start_pos do
        if is_declaration(line, start_pos, end_pos) then
          position = { line = line_number, column = start_pos }
          break
        end
        if not first_match then
          first_match = { line = line_number, column = start_pos }
        end
        start_pos, end_pos = find_word(line, token, end_pos + 1)
      end
      if position then
        break
      end
    end
  end
  handle:close()
  return position or first_match
end

local function expand_arguments(arguments, values)
  local expanded = {}
  for _, argument in ipairs(arguments or {}) do
    expanded[#expanded + 1] = (argument:gsub('{(%a+)}', values))
  end
  return expanded
end

local function launch_editor(pane, target, settings)
  local cwd = pane_working_directory(pane)
  local file = resolve_path(target.path, cwd)
  local line, column = target.line, target.column
  if target.symbol then
    local position = find_symbol_position(file, target.symbol, target.separator)
    if position then
      line, column = position.line, position.column
    end
  end
  local arguments = expand_arguments(settings.args, {
    file = file,
    line = line,
    column = column,
  })
  local argv = { settings.command }
  for _, value in ipairs(arguments) do
    argv[#argv + 1] = value
  end
  local ok, err = pcall(wezterm.background_child_process, argv)
  if not ok then
    wezterm.log_error('open-in-editor: ' .. tostring(err))
  end
end

function M.handle_uri(_, pane, uri, settings)
  local prefix = settings.scheme .. ':'
  if uri:sub(1, #prefix) ~= prefix then
    return nil
  end
  local target = parse_target(uri:sub(#prefix + 1))
  if not target then
    return false
  end
  launch_editor(pane, target, settings)
  return false
end

-- Adds the hyperlink rule and click handler to the WezTerm config.
function M.apply(config, options)
  options = options or {}
  local settings = {
    command = options.command or DEFAULT_SETTINGS.command,
    args = options.args or DEFAULT_SETTINGS.args,
    extensions = options.extensions or DEFAULT_SETTINGS.extensions,
    scheme = options.scheme or URI_SCHEME,
  }

  local base_rules = config.hyperlink_rules or wezterm.default_hyperlink_rules()
  local rules = {
    {
      regex = build_regex(settings.extensions),
      format = settings.scheme .. ':$0',
      highlight = 0,
    },
  }
  for _, rule in ipairs(base_rules) do
    rules[#rules + 1] = rule
  end
  config.hyperlink_rules = rules

  if not event_registered then
    event_registered = true
    wezterm.on('open-uri', function(window, pane, uri)
      return M.handle_uri(window, pane, uri, settings)
    end)
  end

  return settings
end

M._internal = {
  build_regex = build_regex,
  parse_target = parse_target,
  resolve_path = resolve_path,
  expand_arguments = expand_arguments,
  find_symbol_position = find_symbol_position,
  pane_working_directory = pane_working_directory,
  percent_decode = percent_decode,
}

return M
