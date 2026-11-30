-- Headless solve-through test. Run with tests/run.sh (or see README).
-- Drives the whole game with nvim_input, the same way a player would type.
local root = vim.fn.fnamemodify(debug.getinfo(1, 'S').source:sub(2), ':p:h:h')
vim.opt.runtimepath:prepend(root)

local api = vim.api
local results, failures = {}, 0
local function check(cond, name, detail)
  table.insert(results, (cond and 'ok   ' or 'FAIL ') .. name .. ((not cond and detail) and ('  -- ' .. tostring(detail)) or ''))
  if not cond then
    failures = failures + 1
  end
end

local game = require('escape_vim')
local state = require('escape_vim.state')
local S = game._S
local certificate

local co
local function sleep(ms)
  vim.defer_fn(function()
    local ok, err = coroutine.resume(co)
    if not ok then
      table.insert(results, 'FAIL crashed: ' .. tostring(err))
      failures = failures + 1
      vim.fn.writefile(results, vim.env.ESCAPE_VIM_TEST_OUT)
      vim.cmd('cquit 1')
    end
  end, ms)
  coroutine.yield()
end
local function feed(keys)
  api.nvim_input(keys)
  sleep(60)
end
local function wait(cond, ms)
  local t = 0
  while not cond() and t < (ms or 3000) do
    sleep(20)
    t = t + 20
  end
  return cond()
end
local function popup()
  for _, w in ipairs(api.nvim_list_wins()) do
    if api.nvim_win_get_config(w).relative ~= '' then
      return true
    end
  end
  return false
end
local function room_id()
  return S.room and S.room.id
end
local function main_lines()
  return api.nvim_buf_get_lines(S.ctx.layout.main, 0, -1, false)
end
local function finish_room(id, next_id)
  check(wait(popup), id .. ': solved popup appears')
  check(state.data.solved[id] == true, id .. ': marked solved')
  feed('<CR>')
  check(wait(function()
    return room_id() == next_id
  end), id .. ': moves on to ' .. next_id, room_id())
end

local function run()
  -- intro + name
  check(wait(popup), 'intro popup shows')
  feed('<CR>')
  sleep(100)
  feed('Tester<CR>')
  check(wait(function()
    return room_id() == 'cell'
  end), 'room 1 loads after the name prompt')
  check(state.data.name == 'Tester', 'name stored')

  -- the jail
  for i, keys in ipairs({ ':q<CR>', ':q!<CR>', ':qa!<CR>', ':sil! wq<CR>', ':x<CR>', 'ZZ', ':exe "qa!"<CR>', ':cq<CR>', ':lua os.exit()<CR>', ':windo q<CR>' }) do
    feed(keys)
    check(state.data.attempts == i, 'blocked: ' .. keys, state.data.attempts)
  end
  feed('<C-c>')
  feed(':qa<CR>')
  check(state.data.attempts == 11, 'blocked: <C-c> bait then :qa')
  feed('q:')
  sleep(150)
  check(vim.fn.getcmdwintype() == '' and state.data.attempts == 12, 'command-line window is boarded up')

  -- :help works and :q closes it without counting as an escape attempt or as room keystrokes
  feed(':help motion.txt<CR>')
  check(vim.bo.filetype == 'help', 'help opens')
  local keys_before = state.data.keys.cell or 0
  feed('jjjj')
  feed(':q<CR>')
  check(vim.bo.filetype ~= 'help' and state.data.attempts == 12, ':q closes help without a taunt')
  check((state.data.keys.cell or 0) == keys_before, 'keys typed in help are not counted', state.data.keys.cell)

  feed(':Exeunt<CR>')
  check(not state.data.escaped and room_id() == 'cell', 'the word does nothing before all letters are found')

  -- Room 1: the maze
  local start = api.nvim_win_get_cursor(0)
  feed('k')
  check(vim.deep_equal(api.nvim_win_get_cursor(0), start), 'cell: walking into a wall bumps you back')
  feed('3l')
  feed('j')
  check(vim.deep_equal(api.nvim_win_get_cursor(0), { start[1], start[2] + 3 }), 'cell: wall below blocks j')
  feed('3h')
  for _, move in ipairs({ '6l', '2j', '6h', '2j', '18l', '2j', '18h', '2j', '24l', '2k', '4h', '4k', '12h', '2k', '14l', '4j', '4l', '4j', '5l' }) do
    feed(move)
  end
  finish_room('cell', 'scribe')

  -- Room 2: the diary
  feed('u')
  check(#main_lines() == 8, 'scribe: undo right after loading does not wipe the room')
  feed('2j$bia <Esc>')
  feed('j0/nn<CR>x')
  feed('j$i at me<Esc>')
  feed('jA.<Esc>')
  feed(':w<CR>')
  feed('joDay 6. o opens a new line.<Esc>')
  finish_room('scribe', 'archive')

  -- Room 3: scavenger hunt (with a hint on the way)
  feed(':Hint<CR>')
  check(popup() and state.data.hints.archive == 1, 'archive: :Hint shows a popup and is counted')
  feed('<CR>')
  check(wait(function()
    return not popup()
  end), 'archive: hint popup closes')
  feed(':120<CR>')
  feed('/moth<CR>')
  feed('n')
  feed('n')
  check(api.nvim_win_get_cursor(0)[1] == 231, 'archive: third moth after line 120 is line 231', api.nvim_win_get_cursor(0)[1])
  feed('G')
  feed('gg')
  finish_room('archive', 'storeroom')

  -- Room 4: inventory
  feed('3j3wdw')
  feed('jdd')
  feed('yyp')
  feed('j03wcwgolden<Esc>')
  feed(':Journal<CR>')
  check(popup(), 'journal opens')
  feed('q')
  wait(function()
    return not popup()
  end)
  feed('jddp')
  finish_room('storeroom', 'workshop')

  -- Room 5: text objects and dot
  feed('2jci"open<Esc>')
  feed('j.')
  feed('j.')
  feed('jci"me<Esc>')
  feed('jdi(')
  feed('j03wciwspin<Esc>')
  feed('w.w.w.')
  finish_room('workshop', 'window')

  -- Room 6: visual mode
  local room = S.room
  feed(':' .. room.plank_row .. '<CR>')
  feed('Vd')
  feed('gg0')
  for _ = 1, #room.bars do
    feed('f|')
    feed('<C-v>Gd')
  end
  check(vim.deep_equal(main_lines(), room.clean), 'window: bars and plank are gone')
  finish_room('window', 'door')

  -- Room 7: the door
  feed(':Exit<CR>')
  check(not state.data.escaped, 'door: wrong word does nothing')
  feed(':Exeunt<CR>')
  check(wait(function()
    return certificate ~= nil
  end, 6000), 'door: :Exeunt opens the door')
  local p = state.paths()
  check(vim.fn.filereadable(p.marker) == 1, 'escape marker written')
  local cert = table.concat(vim.fn.readfile(p.cert), '\n')
  check(cert:find('Tester', 1, true) ~= nil, 'certificate names the player')
  check(state.data.attempts == 12, 'certificate counts 12 escape attempts', state.data.attempts)
  for _, id in ipairs({ 'cell', 'scribe', 'archive', 'storeroom', 'workshop', 'window', 'door' }) do
    check((state.data.keys[id] or 0) > 0, 'keys counted in ' .. id, state.data.keys[id])
  end
  table.insert(results, '')
  vim.list_extend(results, certificate)
end

local function done()
  table.insert(results, '')
  table.insert(results, failures == 0 and 'ALL PASSED' or (failures .. ' FAILED'))
  vim.fn.writefile(results, vim.env.ESCAPE_VIM_TEST_OUT)
  vim.cmd(failures == 0 and 'qall!' or 'cquit 1')
end

game.start({
  exit = function(cert)
    certificate = cert
  end,
})

-- watchdog: never hang forever
vim.defer_fn(function()
  table.insert(results, 'FAIL watchdog: test took longer than 90s')
  vim.fn.writefile(results, vim.env.ESCAPE_VIM_TEST_OUT)
  vim.cmd('cquit 1')
end, 90000)

api.nvim_create_autocmd('VimEnter', {
  once = true,
  callback = function()
    co = coroutine.create(function()
      sleep(300)
      run()
      done()
    end)
    vim.schedule(function()
      coroutine.resume(co)
    end)
  end,
})
