-- Rendering helpers: tiny markup, narration panel, popups, highlights.
local api = vim.api
local util = require('escape_vim.util')

local M = {}

M.ns = api.nvim_create_namespace('escape_vim_ui')

function M.highlights()
  local function set(name, val)
    val.default = true
    api.nvim_set_hl(0, name, val)
  end
  set('EscapeVimTitle', { link = 'Title' })
  set('EscapeVimKey', { link = 'Special' })
  set('EscapeVimDim', { link = 'Comment' })
  set('EscapeVimGood', { link = 'DiagnosticOk' })
  set('EscapeVimBad', { link = 'ErrorMsg' })
  set('EscapeVimNarration', { link = 'NormalFloat' })
  set('EscapeVimLabel', { link = 'Search' })
  set('EscapeVimWall', { link = 'NonText' })
  set('EscapeVimDoor', { link = 'DiagnosticWarn' })
  set('EscapeVimPlayer', { link = 'DiagnosticError' })
  set('EscapeVimBars', { link = 'DiagnosticInfo' })
  set('EscapeVimArt', { link = 'DiagnosticWarn' })
  set('EscapeVimLight', { link = 'DiagnosticWarn' })
end

--- Tiny markup: '# ' title line, '~ ' dim line, '+ ' good line, '! ' bad line, `backticks` = keys.
---@return string[] lines, table[] highlights {row, col_start, col_end, group}
function M.markup(lines)
  local out, hls = {}, {}
  local prefixes = { ['# '] = 'EscapeVimTitle', ['~ '] = 'EscapeVimDim', ['+ '] = 'EscapeVimGood', ['! '] = 'EscapeVimBad' }
  for i, raw in ipairs(lines) do
    local s, line_hl = raw, prefixes[raw:sub(1, 2)]
    if line_hl then
      s = s:sub(3)
    end
    local text, idx = '', 1
    local keys = {}
    while true do
      local a = s:find('`', idx, true)
      local b = a and s:find('`', a + 1, true)
      if not b then
        text = text .. s:sub(idx)
        break
      end
      text = text .. s:sub(idx, a - 1)
      local start = #text
      text = text .. s:sub(a + 1, b - 1)
      table.insert(keys, { i - 1, start, #text, 'EscapeVimKey' })
      idx = b + 1
    end
    if line_hl and #text > 0 then
      table.insert(hls, { i - 1, 0, #text, line_hl })
    end
    vim.list_extend(hls, keys)
    out[i] = text
  end
  return out, hls
end

--- Replace a buffer's content with marked-up lines.
function M.render(buf, lines, indent)
  indent = indent or ''
  local text, hls = M.markup(lines)
  for i, l in ipairs(text) do
    text[i] = (l == '' and '' or indent .. l)
  end
  local was = vim.bo[buf].modifiable
  vim.bo[buf].modifiable = true
  api.nvim_buf_set_lines(buf, 0, -1, false, text)
  vim.bo[buf].modifiable = was
  vim.bo[buf].modified = false
  api.nvim_buf_clear_namespace(buf, M.ns, 0, -1)
  for _, h in ipairs(hls) do
    if text[h[1] + 1] ~= '' then
      api.nvim_buf_set_extmark(buf, M.ns, h[1], h[2] + #indent, {
        end_col = h[3] + #indent,
        hl_group = h[4],
        priority = h[4] == 'EscapeVimKey' and 210 or 200,
      })
    end
  end
  return text
end

function M.wset(win, opts)
  for k, v in pairs(opts) do
    pcall(api.nvim_set_option_value, k, v, { win = win, scope = 'local' })
  end
end

function M.is_float(win)
  return api.nvim_win_get_config(win).relative ~= ''
end

-- Popups ---------------------------------------------------------------------

local popups = {}

---@param o {title?: string, lines: string[], on_close?: fun(), min_width?: integer}
function M.popup(o)
  local buf = api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = 'wipe'
  local text = M.render(buf, vim.list_extend({ '' }, vim.list_extend(vim.deepcopy(o.lines), { '' })), '  ')
  vim.bo[buf].modifiable = false

  local width = o.min_width or 44
  for _, l in ipairs(text) do
    width = math.max(width, util.width(l) + 2)
  end
  width = math.min(width, vim.o.columns - 4)
  local height = math.min(#text, vim.o.lines - 4)

  local win = api.nvim_open_win(buf, true, {
    relative = 'editor',
    style = 'minimal',
    border = 'rounded',
    width = width,
    height = height,
    row = math.max(0, math.floor((vim.o.lines - height) / 2) - 2),
    col = math.floor((vim.o.columns - width) / 2),
    title = o.title and (' ' .. o.title .. ' ') or nil,
    title_pos = o.title and 'center' or nil,
    zindex = 60,
  })
  M.wset(win, { wrap = true, linebreak = true, breakindent = true, cursorline = false, winhighlight = 'NormalFloat:EscapeVimNarration' })
  local h = api.nvim_win_text_height(win, {}).all
  if h > height then
    api.nvim_win_set_height(win, math.min(h, vim.o.lines - 4))
  end

  local p = { win = win, closed = false }
  popups[win] = p
  local function close(silent)
    if p.closed then
      return
    end
    p.closed = true
    popups[win] = nil
    if api.nvim_win_is_valid(win) then
      pcall(api.nvim_win_close, win, true)
    end
    if o.on_close and not silent then
      vim.schedule(o.on_close)
    end
  end
  p.close = close
  for _, k in ipairs({ '<CR>', 'q', '<Esc>', '<Space>' }) do
    vim.keymap.set('n', k, function()
      close()
    end, { buffer = buf, nowait = true })
  end
  api.nvim_create_autocmd('WinClosed', {
    pattern = tostring(win),
    once = true,
    callback = function()
      close()
    end,
  })
  api.nvim_create_autocmd('WinLeave', {
    buffer = buf,
    once = true,
    callback = function()
      vim.schedule(function()
        close()
      end)
    end,
  })
  return win
end

--- Close every popup without running its on_close callback.
function M.close_popups()
  for _, p in pairs(popups) do
    p.close(true)
  end
end

function M.popup_open()
  return next(popups) ~= nil
end

return M
