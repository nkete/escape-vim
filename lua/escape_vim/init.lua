-- Escape Vim: an escape room inside Neovim.
local api = vim.api
local state = require('escape_vim.state')
local ui = require('escape_vim.ui')
local jail = require('escape_vim.jail')
local util = require('escape_vim.util')

local M = {}

---@class EscapeVimConfig
---@field launcher boolean  started by bin/escape-vim (exit for real when escaping)
---@field exit? fun(certificate: string[])  override what happens after escaping (used by tests)
M.config = { launcher = false }

local S = {
  active = false,
  bufs = {}, -- room buffers (keystrokes are counted while one of these is current)
  wins = {}, -- game windows: main / side / narration
  ns = api.nvim_create_namespace('escape_vim'),
}
M._S = S

local function rooms()
  return require('escape_vim.rooms')
end

local function puzzle_count()
  local n = 0
  for _, r in ipairs(rooms()) do
    if r.letter then
      n = n + 1
    end
  end
  return n
end

local function solved_count()
  local n = 0
  for _, r in ipairs(rooms()) do
    if r.letter and state.data.solved[r.id] then
      n = n + 1
    end
  end
  return n
end

--- Letters found so far, in word order ('_' for missing ones).
function M.letters()
  local out = {}
  for i = 1, puzzle_count() do
    out[i] = '_'
  end
  for _, r in ipairs(rooms()) do
    if r.letter and state.data.solved[r.id] then
      out[r.letter.pos] = util.rot13(r.letter.enc)
    end
  end
  return out
end

function M.say(msg, hl)
  msg = msg:gsub('\n', ' ')
  local max = vim.o.columns - 2
  if util.width(msg) > max then
    msg = vim.fn.strcharpart(msg, 0, max - 1) .. '…'
  end
  api.nvim_echo({ { msg, hl or 'Normal' } }, false, {})
end

-- Window layout ----------------------------------------------------------------

local function main_win_candidate()
  local cur = api.nvim_get_current_win()
  if not ui.is_float(cur) then
    return cur
  end
  for _, w in ipairs(api.nvim_tabpage_list_wins(0)) do
    if not ui.is_float(w) then
      return w
    end
  end
  return cur
end

local function base_wopts(o)
  return {
    number = o.number or false,
    relativenumber = false,
    wrap = o.wrap or false,
    linebreak = o.wrap or false,
    signcolumn = 'no',
    foldcolumn = '0',
    foldenable = false,
    cursorline = o.cursorline or false,
    cursorcolumn = false,
    spell = false,
    list = false,
    colorcolumn = '',
    scrolloff = 2,
    statuscolumn = '',
    winhighlight = '',
    winfixheight = false,
    winbar = '',
  }
end

local function fit_narration()
  local nw
  for w, role in pairs(S.wins) do
    if role == 'narration' and api.nvim_win_is_valid(w) then
      nw = w
    end
  end
  if not nw then
    return
  end
  local h = api.nvim_win_text_height(nw, {}).all
  api.nvim_win_set_height(nw, math.max(1, math.min(h, math.floor(vim.o.lines * 0.45))))
end

--- (Re)build the windows for the current room around its existing buffers.
function M.relayout()
  local ctx = S.ctx
  if not ctx then
    return
  end
  local L = ctx.layout
  if not (L.main and api.nvim_buf_is_valid(L.main)) or (L.side and not api.nvim_buf_is_valid(L.side)) then
    return M.load_room(S.index)
  end
  S.relayouting = true
  vim.cmd('silent! diffoff!')
  local win = main_win_candidate()
  api.nvim_set_current_win(win)
  api.nvim_win_set_buf(win, L.main)
  vim.cmd('silent! only!')
  S.wins = { [win] = 'main' }
  local mo = base_wopts(L.main_opts)
  if L.main_opts.label then
    mo.winbar = '%#EscapeVimLabel# ' .. L.main_opts.label .. ' %* edit this one'
  end
  ui.wset(win, mo)

  if L.side then
    local sw = api.nvim_open_win(L.side, false, { split = 'right', win = win })
    local so = base_wopts(L.side_opts)
    so.winbar = '%#EscapeVimLabel# TARGET %* (read-only)'
    ui.wset(sw, so)
    S.wins[sw] = 'side'
    if L.diff then
      for _, w in ipairs({ win, sw }) do
        api.nvim_win_call(w, function()
          vim.cmd('diffthis')
        end)
        ui.wset(w, { foldenable = false, foldcolumn = '0', wrap = false })
      end
    end
  end

  local nw = api.nvim_open_win(S.narr_buf, false, { split = 'above', win = -1, height = 3 })
  ui.wset(nw, {
    number = false,
    relativenumber = false,
    wrap = true,
    linebreak = true,
    breakindent = true,
    cursorline = false,
    signcolumn = 'no',
    foldcolumn = '0',
    winfixheight = true,
    winbar = '',
    list = false,
    winhighlight = 'Normal:EscapeVimNarration,EndOfBuffer:EscapeVimNarration',
  })
  S.wins[nw] = 'narration'
  fit_narration()

  api.nvim_set_current_win(win)
  if ctx.after_layout then
    ctx.after_layout(win)
  end
  S.relayouting = false
end

-- Rooms -------------------------------------------------------------------------

local function new_ctx(room, index)
  local ctx = {
    room = room,
    index = index,
    ns = S.ns,
    layout = {},
    group = api.nvim_create_augroup('escape_vim_room', { clear = true }),
  }

  function ctx.buffer(lines, opts)
    opts = opts or {}
    local buf = api.nvim_create_buf(false, true)
    vim.bo[buf].undolevels = -1
    api.nvim_buf_set_lines(buf, 0, -1, false, lines)
    vim.bo[buf].undolevels = vim.go.undolevels
    vim.bo[buf].buftype = 'acwrite'
    vim.bo[buf].bufhidden = 'hide'
    vim.bo[buf].swapfile = false
    vim.bo[buf].modified = false
    vim.bo[buf].modifiable = opts.modifiable ~= false
    vim.bo[buf].textwidth = 0
    vim.bo[buf].autoindent = false
    if opts.name then
      pcall(api.nvim_buf_set_name, buf, opts.name)
    end
    api.nvim_create_autocmd('BufWriteCmd', {
      group = ctx.group,
      buffer = buf,
      callback = function()
        vim.bo[buf].modified = false
        M.say('Saved. (Not that it matters in here.)', 'EscapeVimDim')
      end,
    })
    api.nvim_create_autocmd({ 'BufDelete', 'BufWipeout' }, {
      group = ctx.group,
      buffer = buf,
      callback = function()
        if S.relayouting or S.leaving then
          return
        end
        vim.schedule(function()
          M.say('The room rebuilds itself around you.', 'WarningMsg')
          M.load_room(S.index)
        end)
      end,
    })
    S.bufs[buf] = true
    return buf
  end

  function ctx.main(lines, opts)
    opts = opts or {}
    local buf = ctx.buffer(lines, opts)
    ctx.layout.main, ctx.layout.main_opts = buf, opts
    return buf
  end

  function ctx.side(lines, opts)
    opts = opts or {}
    opts.modifiable = false
    local buf = ctx.buffer(lines, opts)
    ctx.layout.side, ctx.layout.side_opts = buf, opts
    return buf
  end

  function ctx.on(event, opts)
    opts.group = ctx.group
    return api.nvim_create_autocmd(event, opts)
  end

  function ctx.narrate(lines)
    ui.render(S.narr_buf, lines, ' ')
    fit_narration()
  end

  function ctx.solve()
    M.solve(ctx)
  end

  ctx.say = M.say
  ctx.letters = M.letters
  return ctx
end

local function close_floats()
  ui.close_popups()
  for _, w in ipairs(api.nvim_list_wins()) do
    if ui.is_float(w) then
      pcall(api.nvim_win_close, w, true)
    end
  end
end

function M.load_room(i)
  local list = rooms()
  i = math.max(1, math.min(i or 1, #list))
  S.relayouting = true
  close_floats()
  vim.cmd('silent! diffoff!')
  if S.ctx then
    pcall(api.nvim_del_augroup_by_id, S.ctx.group)
  end

  -- park the window on a throwaway buffer, then clear out the previous room
  local win = main_win_candidate()
  api.nvim_set_current_win(win)
  local tmp = api.nvim_create_buf(false, true)
  vim.bo[tmp].bufhidden = 'wipe'
  api.nvim_win_set_buf(win, tmp)
  vim.cmd('silent! only!')
  for buf in pairs(S.bufs) do
    if api.nvim_buf_is_valid(buf) then
      pcall(api.nvim_buf_delete, buf, { force = true })
    end
  end
  if S.narr_buf and api.nvim_buf_is_valid(S.narr_buf) then
    pcall(api.nvim_buf_delete, S.narr_buf, { force = true })
  end
  S.bufs, S.wins = {}, {}

  local room = list[i]
  S.room, S.index, S.solving = room, i, false
  state.data.room = i
  state.save()

  S.narr_buf = api.nvim_create_buf(false, true)
  vim.bo[S.narr_buf].bufhidden = 'hide'
  ui.render(S.narr_buf, room.narration, ' ')
  vim.bo[S.narr_buf].modifiable = false

  local ctx = new_ctx(room, i)
  S.ctx = ctx
  room.build(ctx)
  S.relayouting = false
  M.relayout()
  vim.fn.setreg('/', '') -- no leftover search highlights from the previous room
  vim.cmd('redraw')
end

function M.solve(ctx)
  if ctx ~= S.ctx or S.solving then
    return
  end
  S.solving = true
  local room, d = ctx.room, state.data
  d.solved[room.id] = true
  d.room = ctx.index + 1
  state.save()
  local letter = util.rot13(room.letter.enc)
  local lines = {
    room.reveal,
    '',
    ('#      The %s letter of the word of power is   %s'):format(util.ordinal(room.letter.pos), letter),
    '',
    ('~ Letters found: %s   (%d of %d)'):format(table.concat(M.letters(), ' '), solved_count(), puzzle_count()),
    '~ Press <Enter> to walk on.',
  }
  vim.defer_fn(function()
    if S.ctx ~= ctx then
      return
    end
    vim.cmd('stopinsert')
    ui.popup({
      title = ('Room %d solved'):format(ctx.index),
      lines = lines,
      on_close = function()
        if S.ctx == ctx and not S.escaping then
          M.load_room(ctx.index + 1)
        end
      end,
    })
  end, 150)
end

-- The way out -----------------------------------------------------------------

function M.speak()
  local have, need = solved_count(), puzzle_count()
  if have < need then
    M.say(('The word echoes off the walls, but nothing listens yet. You have earned %d of %d letters.'):format(have, need), 'WarningMsg')
    return
  end
  M.escape()
end

local function rank(d, hints)
  local r
  if hints == 0 then
    r = 'Escape Artist'
  elseif hints <= 3 then
    r = 'Modal Apprentice'
  elseif hints <= 8 then
    r = 'Determined Survivor'
  else
    r = 'Rescued by Hints'
  end
  if d.attempts >= 15 then
    r = r .. ', Persistent Quitter'
  end
  if (d.forced_exits or 0) > 0 then
    r = r .. ', Wall Breaker'
  end
  return r
end

function M.certificate()
  local d = state.data
  local W = 52
  local hints = state.total('hints')
  local out = {}
  local function row(s, align)
    table.insert(out, '  ║ ' .. util.pad(s, W, align) .. ' ║')
  end
  table.insert(out, '  ╔' .. string.rep('═', W + 2) .. '╗')
  row('')
  row('C E R T I F I C A T E   O F   E S C A P E', 'center')
  row('')
  row('This certifies that', 'center')
  row(d.name or 'an unnamed prisoner', 'center')
  row(('escaped from Vim on %s.'):format(os.date('%Y-%m-%d at %H:%M', d.escaped_at or os.time())), 'center')
  row('')
  row(('  Time inside           %s'):format(util.clock(state.elapsed())))
  row(('  Hints used            %d'):format(hints))
  row(('  Escape attempts       %d   (:q and friends)'):format(d.attempts))
  row(('  Brute-force exits     %d'):format(d.forced_exits or 0))
  row('')
  row(('  %-26s %6s %6s'):format('Room', 'keys', 'par'))
  local tk, tp = 0, 0
  for i, r in ipairs(rooms()) do
    local k = d.keys[r.id] or 0
    tk, tp = tk + k, tp + (r.par or 0)
    row(('  %d %-24s %6d %6s'):format(i, r.title, k, r.par or '-'))
  end
  row(('  %-26s %6d %6d'):format('Total', tk, tp))
  row('')
  row('Rank: ' .. rank(d, hints), 'center')
  row('')
  table.insert(out, '  ╚' .. string.rep('═', W + 2) .. '╝')
  return out
end

function M.escape()
  if S.escaping then
    return
  end
  S.escaping = true
  local d = state.data
  d.final_elapsed = state.elapsed()
  d.escaped, d.escaped_at, d.running = true, os.time(), false
  state.save()
  local cert = M.certificate()
  local p = state.paths()
  vim.fn.writefile(cert, p.cert)
  vim.fn.writefile({ tostring(d.escaped_at) }, p.marker)
  ui.close_popups()

  local function finish()
    if M.config.exit then
      return M.config.exit(cert)
    end
    if M.config.launcher then
      vim.cmd('qall!')
      return
    end
    M.stop()
    ui.popup({
      title = 'You are free',
      lines = vim.list_extend(vim.deepcopy(cert), { '', '~ Press <Enter> to leave Vim. For real this time.' }),
      on_close = function()
        vim.cmd('confirm qall')
      end,
    })
  end
  if S.ctx and S.ctx.animate then
    S.ctx.animate(finish)
  else
    finish()
  end
end

-- Commands ----------------------------------------------------------------------

function M.hint()
  local room, d = S.room, state.data
  if not room then
    return
  end
  local n = d.hints[room.id] or 0
  if n < #room.hints then
    n = n + 1
    d.hints[room.id] = n
    state.save()
  end
  local lines = {}
  for i = 1, n do
    table.insert(lines, ('# Hint %d'):format(i))
    table.insert(lines, room.hints[i])
    table.insert(lines, '')
  end
  if n == #room.hints then
    table.insert(lines, '~ That was the last hint for this room.')
  else
    table.insert(lines, '~ Still stuck? :Hint again for a bigger one. Hints are noted on your certificate.')
  end
  ui.popup({ title = room.title .. ' · hints', lines = lines })
end

function M.journal()
  local d = state.data
  local lines = { '# Journal of ' .. (d.name or 'a prisoner'), '' }
  for i, r in ipairs(rooms()) do
    if r.letter then
      local mark, note = ' ', ''
      if d.solved[r.id] then
        mark = '✓'
        note = ('the %s letter is %s'):format(util.ordinal(r.letter.pos), util.rot13(r.letter.enc))
      elseif i == S.index then
        mark = '▸'
        note = '(you are here)'
      end
      table.insert(lines, ('  %s  %d  %-20s %s'):format(mark, i, r.title, note))
    end
  end
  table.insert(lines, '')
  table.insert(lines, '#   The word of power:   ' .. table.concat(M.letters(), '  '))
  table.insert(lines, '')
  table.insert(lines, ('~ Time inside %s · hints %d · escape attempts %d'):format(util.clock(state.elapsed()), state.total('hints'), d.attempts))
  ui.popup({ title = 'Journal', lines = lines })
end

--- Global status line: where you are on the left, your stats on the right.
function M.statusline()
  local room = S.room
  if not room or not state.data then
    return ' ESCAPE VIM'
  end
  local d = state.data
  local keys = d.keys[room.id] or 0
  local time, hints = util.clock(state.elapsed()), state.total('hints')
  local long = ('time %s · %s · hints %d · escape attempts %d '):format(
    time,
    room.par and ('keys %d (par %d)'):format(keys, room.par) or ('keys %d'):format(keys),
    hints,
    d.attempts
  )
  local short = ('%s · keys %d%s · hints %d · tries %d '):format(time, keys, room.par and ('/' .. room.par) or '', hints, d.attempts)
  local where = (' Room %d/%d'):format(S.index, #rooms())
  local titled = where .. ' · ' .. room.title
  -- pick the most talkative version that fits the screen
  local left, right = where, short
  for _, c in ipairs({ { titled, long }, { where, long }, { titled, short } }) do
    if 12 + util.width(c[1]) + 1 + util.width(c[2]) <= vim.o.columns then
      left, right = c[1], c[2]
      break
    end
  end
  return ('%%#EscapeVimLabel# ESCAPE VIM %%*%%<%s %%=%s'):format(left:gsub('%%', '%%%%'), right)
end

local function setup_options()
  local o = vim.o
  o.mouse = ''
  o.swapfile = false
  o.undofile = false
  o.shortmess = o.shortmess .. 'IsS'
  o.hlsearch = true
  o.incsearch = true
  o.ignorecase = false
  o.smartcase = false
  o.wrapscan = true
  o.showmode = true
  o.showcmd = true
  o.ruler = true
  o.laststatus = 3
  o.statusline = "%{%v:lua.require'escape_vim'.statusline()%}"
  o.showtabline = 0
  o.startofline = false
  o.virtualedit = ''
  o.confirm = false
  o.title = true
  o.titlestring = 'Escape Vim'
  o.fillchars = 'eob: ,diff:╱'
  o.timeoutlen = 1000
  pcall(function()
    vim.opt.diffopt:append({ 'inline:char', 'algorithm:patience' })
  end)
end

local KEY_IGNORE = {}
for _, k in ipairs({ '<FocusGained>', '<FocusLost>', '<Ignore>', '<CursorHold>', '<MouseMove>' }) do
  KEY_IGNORE[vim.keycode(k)] = true
end

local function count_keys(_, typed)
  if not S.active or not typed or typed == '' or KEY_IGNORE[typed] or not S.room then
    return
  end
  if not S.bufs[api.nvim_get_current_buf()] then
    return
  end
  local keys = state.data.keys
  keys[S.room.id] = (keys[S.room.id] or 0) + 1
end

local function setup_commands()
  local cmd = api.nvim_create_user_command
  cmd('Hint', M.hint, { desc = 'Escape Vim: get a hint for this room' })
  cmd('Journal', M.journal, { desc = 'Escape Vim: letters found so far' })
  cmd('Reset', function()
    M.load_room(S.index)
    M.say('The room resets itself, as if you were never here.', 'EscapeVimDim')
  end, { desc = 'Escape Vim: restore the current room' })
  cmd('Room', function()
    M.relayout()
  end, { desc = 'Escape Vim: rebuild the room layout' })
end

local function on_attempt(msg)
  local d = state.data
  d.attempts = d.attempts + 1
  local extra = ''
  if d.attempts == 3 then
    extra = '  (The way out is not a command you know. Yet.)'
  elseif d.attempts == 10 then
    extra = '  (Ten attempts. This is going on your certificate.)'
  elseif d.attempts % 25 == 0 then
    extra = ('  (%d. The walls have started keeping a tally.)'):format(d.attempts)
  end
  M.say(msg .. extra, 'ErrorMsg')
  state.save()
end

local function intro()
  ui.popup({
    title = 'Escape Vim',
    min_width = 60,
    lines = {
      '# You opened Vim to fix one typo. That was a long time ago.',
      '',
      'Vim has modes. In NORMAL mode, where you are now, every key is a',
      'command: `j` moves down, `x` deletes a character. Press `i` to switch to',
      'INSERT mode and type text; press `<Esc>` to get back to Normal mode.',
      'Commands that start with a colon, like `:help`, are typed at the',
      'bottom of the screen and run with <Enter>.',
      '',
      'Six rooms stand between you and your shell. Each one hides a letter',
      'of the word of power. Find all six, then speak the word at the last',
      'door.',
      '',
      '  `:Hint`      when you are stuck (hints are noted on your certificate)',
      '  `:Journal`   the letters you have found so far',
      '  `:Reset`     put the current room back the way it was',
      '  `:help`      the only friend you have in here',
      '',
      '~ Press <Enter> to begin. (Go on, try :q first. Everyone does.)',
    },
    on_close = function()
      vim.ui.input({ prompt = 'What is your name, prisoner? ' }, function(name)
        name = vim.trim(name or '')
        if name == '' then
          name = ('Prisoner #%04d'):format(math.random(1, 9999))
        end
        state.data.name = name
        state.save()
        M.load_room(1)
        M.say(('Welcome, %s. Make yourself at home. You will be here a while.'):format(name), 'EscapeVimDim')
      end)
    end,
  })
end

local function greet()
  local d = state.data
  d.greet = false
  state.save()
  ui.popup({
    title = 'Welcome back',
    lines = {
      ('# You found a way out, %s. It was a trapdoor.'):format(d.name or 'prisoner'),
      '',
      'You land right back where you were. Brute force does not count as',
      'escaping, and the walls have noted it on your certificate.',
      ('~ Brute-force exits so far: %d'):format(d.forced_exits),
      '',
      '~ Press <Enter> to get back to work.',
    },
  })
end

function M.start(opts)
  if vim.v.vim_did_enter == 0 then
    api.nvim_create_autocmd('VimEnter', {
      once = true,
      callback = function()
        vim.schedule(function()
          M.start(opts)
        end)
      end,
    })
    return
  end
  if S.active then
    return M.relayout()
  end
  M.config = vim.tbl_extend('force', M.config, opts or {})
  math.randomseed(os.time())
  local d = state.load()
  ui.highlights()
  if d.escaped then
    ui.popup({
      title = 'Escape Vim',
      lines = vim.list_extend({ 'You already escaped. Run  :EscapeVim reset  to get locked in again.', '' }, M.certificate()),
    })
    return
  end
  if d.running then -- the last session was killed without saying goodbye
    d.forced_exits = d.forced_exits + 1
    d.greet = true
  end
  d.running = true
  S.active = true
  state.save()

  setup_options()
  setup_commands()
  jail.enable({
    attempt = on_attempt,
    speak = M.speak,
    say = M.say,
    is_game_win = function(win)
      return S.wins[win] ~= nil
    end,
    in_door = function()
      return S.room and S.room.id == 'door'
    end,
    unknown = function(word)
      M.say(('The door does not respond to ":%s".'):format(word), 'WarningMsg')
    end,
  })
  S.key_ns = vim.on_key(count_keys, S.key_ns)

  local group = api.nvim_create_augroup('escape_vim', { clear = true })
  api.nvim_create_autocmd('VimLeavePre', {
    group = group,
    callback = function()
      S.leaving = true
      local data = state.data
      if not data.escaped then
        data.forced_exits = data.forced_exits + 1
        data.greet = true
      end
      data.running = false
      state.save()
    end,
  })
  api.nvim_create_autocmd('WinClosed', {
    group = group,
    callback = function(ev)
      local win = tonumber(ev.match)
      if win and S.wins[win] and not S.relayouting and not S.leaving and not S.escaping then
        S.wins[win] = nil
        vim.schedule(function()
          if not S.relayouting and not ui.popup_open() then
            M.relayout()
          end
        end)
      end
    end,
  })
  api.nvim_create_autocmd('VimResized', { group = group, callback = fit_narration })
  api.nvim_create_autocmd('ColorScheme', { group = group, callback = ui.highlights })

  S.timer = vim.uv.new_timer()
  local tick = 0
  S.timer:start(1000, 1000, vim.schedule_wrap(function()
    if not S.active then
      return
    end
    tick = tick + 1
    pcall(vim.cmd, 'redrawstatus!')
    if tick % 10 == 0 then
      state.save()
    end
  end))

  if not d.name then
    intro()
  else
    M.load_room(d.room)
    if d.greet then
      greet()
    end
  end
end

function M.stop()
  S.active = false
  jail.disable()
  if S.timer then
    S.timer:stop()
    S.timer:close()
    S.timer = nil
  end
  if S.key_ns then
    vim.on_key(nil, S.key_ns)
  end
end

function M.reset()
  state.wipe()
  if S.active then
    state.load()
    state.data.running = true
    state.save()
    intro()
  else
    vim.notify('Escape Vim: progress wiped. Run :EscapeVim to get locked in.')
  end
end

return M
