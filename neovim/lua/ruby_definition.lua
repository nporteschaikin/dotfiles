-- `gd` for Ruby. Asks Sorbet first, then covers what Sorbet doesn't answer:
-- symbols that name a method, column or association, such as the `:user` in
-- `belongs_to :user`.

local function uri_of(location) return location.uri or location.targetUri end

local function rank(location)
  local uri = uri_of(location)
  if uri:match('^https?:.*/rbi/core/') then return 2 end -- Ruby itself, on GitHub
  if uri:match('^https?:') then return 3 end -- Ruby's standard library, on GitHub
  if uri:match('%.rbi$') then return 4 end -- gems and generated types
  return 1 -- the project's own code
end

-- Drops duplicates, and keeps only the kind of place that ranks best.
local function best(locations)
  local top, seen, result = math.huge, {}, {}
  for _, location in ipairs(locations) do top = math.min(top, rank(location)) end
  for _, location in ipairs(locations) do
    local range = location.range or location.targetSelectionRange
    local key = uri_of(location) .. ':' .. range.start.line
    if rank(location) == top and not seen[key] then
      seen[key] = true
      table.insert(result, location)
    end
  end
  return result
end

local function open(locations, encoding)
  locations = best(locations)
  if #locations == 0 then
    vim.notify('No definition found')
  elseif uri_of(locations[1]):match('^https?:') then
    vim.ui.open(uri_of(locations[1]))
  elseif #locations == 1 then
    vim.lsp.util.show_document(locations[1], encoding, { focus = true })
  else
    vim.fn.setqflist({}, ' ', {
      title = 'Definitions',
      items = vim.lsp.util.locations_to_items(locations, encoding),
    })
    vim.cmd('botright copen')
  end
end

local function camelize(word)
  return (('_' .. word):gsub('_+(%w)', string.upper))
end

local function singularize(word)
  if word:match('ies$') then return (word:gsub('ies$', 'y')) end
  if word:match('sses$') or word:match('xes$') or word:match('ches$') or word:match('shes$') then
    return (word:gsub('es$', ''))
  end
  return (word:gsub('([^s])s$', '%1'))
end

-- The word under the cursor, and whether it's written as a `:symbol`.
local function word_at_cursor()
  local line, col = vim.api.nvim_get_current_line(), vim.fn.col('.')
  local from = 1
  while true do
    local first, last = line:find('[%a_][%w_]*[?!]?', from)
    if not first then return nil end
    if col >= first - 1 and col <= last then
      local before = line:sub(1, first - 1)
      return line:sub(first, last), before:match(':$') ~= nil and not before:match('::$')
    end
    from = last + 1
  end
end

local function enclosing_class()
  for number = vim.fn.line('.'), 1, -1 do
    local name = vim.fn.getline(number):match('^%s*class%s+([%w_:]+)')
      or vim.fn.getline(number):match('^%s*module%s+([%w_:]+)')
    if name then return name end
  end
end

-- Finds a name in the whole project. Calls back with a list of locations.
local function search(client, bufnr, name, matches, callback)
  client:request('workspace/symbol', { query = name }, function(_, result)
    local found = {}
    for _, symbol in ipairs(result or {}) do
      if matches(symbol) then table.insert(found, symbol.location) end
    end
    callback(found)
  end, bufnr)
end

local function find_class(client, bufnr, name, callback)
  search(client, bufnr, name, function(symbol) return symbol.name == name end, callback)
end

local function find_symbol(client, bufnr, word, class, callback)
  local function is_method(symbol)
    local container = symbol.containerName or ''
    return class ~= nil
      and symbol.name:match('[#.]([^#.]+)$') == word
      and (container == class or vim.startswith(container, class .. '::Generated'))
  end
  search(client, bufnr, word, is_method, function(methods)
    if #methods > 0 and rank(best(methods)[1]) == 1 then return callback(methods) end
    find_class(client, bufnr, camelize(word), function(classes)
      if #classes > 0 then return callback(classes) end
      find_class(client, bufnr, camelize(singularize(word)), function(singular)
        callback(#singular > 0 and singular or methods)
      end)
    end)
  end)
end

return function(client, bufnr)
  local encoding = client.offset_encoding
  local params = vim.lsp.util.make_position_params(0, encoding)
  local word, is_symbol = word_at_cursor()
  local class = enclosing_class()

  client:request('textDocument/definition', params, function(err, result)
    if err then return vim.notify(err.message, vim.log.levels.ERROR) end
    local locations = result or {}
    if uri_of(locations) then locations = { locations } end

    local elsewhere = vim.tbl_filter(function(location)
      local range = location.range or location.targetSelectionRange
      return uri_of(location) ~= params.textDocument.uri or range.start.line ~= params.position.line
    end, locations)

    if word and #elsewhere == 0 and word:match('^%u') then
      find_class(client, bufnr, word, function(classes)
        open(#classes > 0 and classes or locations, encoding)
      end)
    elseif word and is_symbol and #locations == 0 then
      find_symbol(client, bufnr, word, class, function(found) open(found, encoding) end)
    else
      open(#elsewhere > 0 and elsewhere or locations, encoding)
    end
  end, bufnr)
end
