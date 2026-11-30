-- The jail: every ordinary way out of Vim is blocked (and mocked).
local api = vim.api

local M = {}

M.enabled = false
---@type table  set by init.lua: attempt(trigger, parsed), speak(), is_game_win(win), in_door(), unknown(word)
M.handlers = {}

-- sha256 of the word of power (lower case). Not stored in plain text so a peek at the source doesn't spoil it.
local SECRET = '5fc6638eda8274b86dc1ec5665c7017af63ac7cf5ce388cf28ad2b59165f655d'

local QUIT_ONE = { quit = true, wq = true, xit = true, exit = true }
local QUIT_ALL = { qall = true, quitall = true, wqall = true, xall = true, cquit = true }
local SUSPEND = { stop = true, suspend = true }
local WRITERS = { wq = true, xit = true, exit = true, wqall = true, xall = true }
local REPEATERS = { windo = true, bufdo = true, tabdo = true, argdo = true, cdo = true, ldo = true, cfdo = true, lfdo = true }

local GENERIC = {
  'E37: No escape since last change (adding ! won\'t override).',
  'The door is painted on.',
  'You type it. The walls type back: "no".',
  'That command was removed from this prison. Budget cuts.',
  'Quitting is a privilege. You haven\'t earned it yet.',
  'Somewhere, a sysadmin chuckles softly.',
  'Have you tried turning it off and on again? (You can\'t.)',
  'Request denied. Please hold. Your call is important to us.',
  'The cursor blinks at you, unimpressed.',
  'E9001: Freedom not found.',
}

local SPECIAL = {
  first = 'Nice try. Everyone tries :q first.',
  bang = 'Adding ! just makes it louder. The walls don\'t care.',
  all = 'Quit ALL? Bold. Still no.',
  write = 'Saving won\'t save you.',
  cquit = 'Exiting with an error code? Dramatic. Denied.',
  suspend = 'Suspending yourself is not the same as leaving.',
  exe = 'Wrapping it in another command doesn\'t fool anyone.',
  normal = ':normal ZZ? Sneaky. Not sneaky enough.',
  lua = 'Lua won\'t save you either.',
  ZZ = 'ZZ? This is no time to sleep.',
  ZQ = 'ZQ, the quiet way out. Not quiet enough.',
  ctrlw = 'Closing the last window just leaves you sitting in the dark.',
  cmdwin = 'The command-line window is boarded up.',
  bait = 'Ha! You believed the message. That one gets everybody.',
}

local shown = {}
local generic_i = 0
local bait_at = nil

local function message(trigger, parsed)
  local order = { 'first' }
  if trigger == 'bait' then
    order = { 'bait' }
  end
  if parsed then
    if parsed.cmd == 'cquit' then
      table.insert(order, 'cquit')
    end
    if WRITERS[parsed.cmd] then
      table.insert(order, 'write')
    end
    if QUIT_ALL[parsed.cmd] then
      table.insert(order, 'all')
    end
    if parsed.bang then
      table.insert(order, 'bang')
    end
  end
  table.insert(order, trigger)
  for _, key in ipairs(order) do
    if SPECIAL[key] and not shown[key] then
      shown[key] = true
      shown.first = true
      return SPECIAL[key]
    end
  end
  generic_i = generic_i % #GENERIC + 1
  return GENERIC[generic_i]
end

function M.taunt(trigger, parsed)
  local msg = message(trigger, parsed)
  if M.handlers.attempt then
    M.handlers.attempt(msg)
  end
end

local function classify(line, depth)
  depth = depth or 0
  if depth > 3 then
    return nil
  end
  local ok, parsed = pcall(api.nvim_parse_cmd, line, {})
  if not ok or type(parsed) ~= 'table' or not parsed.cmd then
    return nil
  end
  local cmd = parsed.cmd
  local args = table.concat(parsed.args or {}, ' ')
  if QUIT_ONE[cmd] then
    return 'one', parsed
  elseif QUIT_ALL[cmd] then
    return 'all', parsed
  elseif SUSPEND[cmd] then
    return 'suspend', parsed
  elseif cmd == 'wincmd' and (args == 'q' or args == '\17') then
    return 'one', parsed
  elseif cmd == 'execute' then
    local inner = args:match('^%s*"(.*)"%s*$') or args:match("^%s*'(.*)'%s*$")
    if inner and classify(inner, depth + 1) then
      return 'exe', parsed
    end
  elseif REPEATERS[cmd] then
    if classify(args, depth + 1) then
      return 'exe', parsed
    end
  elseif cmd == 'normal' then
    if args:match('Z[ZQ]') then
      return 'normal', parsed
    end
  elseif cmd == 'lua' or cmd == 'luado' or cmd == 'call' then
    local a = args:gsub('%s', '')
    if a:match('os%.exit') or a:match('cmd%.q') or a:match('cmd%.x') or a:match('cmd%(["\']q') or a:match('nvim_command%(["\']q')
      or a:match('execute%(["\']q') then
      return 'lua', parsed
    end
  end
  return nil
end

local function float(win)
  return api.nvim_win_get_config(win).relative ~= ''
end

--- Would closing the current window be harmless (help window, popup, …)?
local function harmless_close()
  local win = api.nvim_get_current_win()
  if M.handlers.is_game_win and M.handlers.is_game_win(win) then
    return false
  end
  if float(win) then
    return true
  end
  local n = 0
  for _, w in ipairs(api.nvim_list_wins()) do
    if not float(w) then
      n = n + 1
    end
  end
  return n > 1
end

--- Decide what happens to a ':' command line. Returns a function to run instead, or nil to execute it.
function M.judge(line)
  local word, rest = line:match('^[%s:]*(%a+)(.*)$')
  if word and rest:match('^!?%s*$') and vim.fn.sha256(word:lower()) == SECRET then
    return function()
      M.handlers.speak()
    end
  end

  local kind, parsed = classify(line)
  if kind == 'one' and harmless_close() then
    return nil
  end
  if kind then
    local trigger = kind
    if kind == 'one' then
      trigger = 'quit'
    end
    if bait_at and (vim.uv.now() - bait_at) < 60000 then
      bait_at = nil
      trigger = 'bait'
    end
    return function()
      M.taunt(trigger, parsed)
    end
  end

  if word and M.handlers.in_door and M.handlers.in_door() and vim.fn.exists(':' .. word) == 0 then
    return function()
      M.handlers.unknown(word)
    end
  end
  return nil
end

local function cmdline_enter(key)
  return function()
    if not M.enabled or vim.fn.getcmdtype() ~= ':' then
      return key
    end
    local ok, verdict = pcall(M.judge, vim.fn.getcmdline())
    if not ok or not verdict then
      return key
    end
    vim.schedule(verdict)
    return '<C-c>'
  end
end

local function say(msg, hl)
  if M.handlers.say then
    M.handlers.say(msg, hl)
  end
end

local function ctrlw_q()
  local win = api.nvim_get_current_win()
  if harmless_close() and not (M.handlers.is_game_win and M.handlers.is_game_win(win)) then
    pcall(api.nvim_win_close, win, false)
  else
    M.taunt('ctrlw')
  end
end

local maps = {}

local function map(modes, lhs, rhs, opts)
  opts = vim.tbl_extend('force', { desc = 'escape-vim' }, opts or {})
  vim.keymap.set(modes, lhs, rhs, opts)
  table.insert(maps, { modes = modes, lhs = lhs })
end

function M.enable(handlers)
  M.handlers = handlers
  if M.enabled then
    return
  end
  M.enabled = true

  for _, key in ipairs({ '<CR>', '<NL>', '<kEnter>' }) do
    map('c', key, cmdline_enter(key), { expr = true })
  end
  map('n', 'ZZ', function()
    M.taunt('ZZ')
  end)
  map('n', 'ZQ', function()
    M.taunt('ZQ')
  end)
  map({ 'n', 'x' }, '<C-z>', function()
    M.taunt('suspend')
  end)
  map('n', '<C-w>q', ctrlw_q)
  map('n', '<C-w><C-q>', ctrlw_q)
  map('n', '<C-c>', function()
    bait_at = vim.uv.now()
    say('Type  :qa  and press <Enter> to exit Nvim', 'Normal')
  end)
  local arrows = {
    ['<Up>'] = 'k',
    ['<Down>'] = 'j',
    ['<Left>'] = 'h',
    ['<Right>'] = 'l',
  }
  for lhs, hjkl in pairs(arrows) do
    map({ 'n', 'x' }, lhs, function()
      say(('The arrow keys are rusted shut. Use  %s  instead  (h ← j ↓ k ↑ l →)'):format(hjkl), 'WarningMsg')
    end)
  end

  M.group = api.nvim_create_augroup('escape_vim_jail', { clear = true })
  api.nvim_create_autocmd('CmdwinEnter', {
    group = M.group,
    callback = function()
      vim.schedule(function()
        if vim.fn.getcmdwintype() ~= '' then
          vim.cmd('quit')
        end
        M.taunt('cmdwin')
      end)
    end,
  })
end

function M.disable()
  if not M.enabled then
    return
  end
  M.enabled = false
  for _, m in ipairs(maps) do
    pcall(vim.keymap.del, m.modes, m.lhs)
  end
  maps = {}
  pcall(api.nvim_del_augroup_by_id, M.group)
end

return M
