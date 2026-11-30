-- Room 6: a barred window. Teaches Visual mode: V for lines, <C-v> for columns.
local util = require('escape_vim.util')

local W = 30 -- inner width of the window frame
local BARS = { 6, 13, 20, 27 } -- bar positions, as columns of the clean inner view
local PLANK_AFTER = 4 -- the plank is nailed in after this inner row

local GLYPHS = {
  { '████  ', '    ██', ' ███  ', '██    ', '██████' },
  { '    ', '████', '    ', '████', '    ' },
  { '██  ██', ' ████ ', '  ██  ', ' ████ ', '██  ██' },
}

local function view()
  local inner = { string.rep(' ', W) }
  for r = 1, 5 do
    table.insert(inner, '    ' .. GLYPHS[1][r] .. '   ' .. GLYPHS[2][r] .. '   ' .. GLYPHS[3][r] .. '    ')
  end
  table.insert(inner, string.rep(' ', W))
  table.insert(inner, util.pad('the second letter', W, 'center'))
  table.insert(inner, string.rep(' ', W))
  return inner
end

local function framed(inner)
  local rows = { '┌' .. string.rep('─', W) .. '┐' }
  for _, s in ipairs(inner) do
    table.insert(rows, '│' .. s .. '│')
  end
  table.insert(rows, '└' .. string.rep('─', W) .. '┘')
  return rows
end

local function add_bars(row)
  local chars = util.chars(row)
  for k = #BARS, 1, -1 do
    table.insert(chars, BARS[k] + 2, '|')
  end
  return table.concat(chars)
end

local CLEAN = framed(view())

local function barred()
  local rows = {}
  for i, row in ipairs(CLEAN) do
    table.insert(rows, add_bars(row))
    if i == PLANK_AFTER + 1 then
      table.insert(rows, add_bars('│' .. string.rep('═', W) .. '│'))
    end
  end
  return rows
end

local room = {
  id = 'window',
  title = 'The Barred Window',
  par = 35,
  letter = { pos = 2, enc = 'K' },
  reveal = 'The bars clatter to the floor. Fresh air! Out there, written in the clouds:',
  clean = CLEAN,
  plank_row = PLANK_AFTER + 2,
  bars = BARS,
  narration = {
    '# ROOM 6 · THE BARRED WINDOW',
    'A window, finally! But a plank is nailed across it and iron bars | block',
    'the view. Remove the plank, then every bar from top to bottom. Keep the frame.',
    '',
    '   `V` select whole lines    `<C-v>` (Ctrl-v) select a block, like a column',
    '   grow the selection with `j` or `G`, then `d` deletes it',
    '   `f|` jump to the next | on the line    `gg` top line    `u` undo',
  },
  hints = {
    'The plank first: put the cursor anywhere on the ═══ line and press `V` then `d`.',
    'A bar is one column wide. Put the cursor on the top of a bar, press `<C-v>` to start a block selection, `G` to stretch it down to the last line, then `d`.',
    'Plank: cursor on it, `Vd`. Then `gg` and, four times: `f|` `<C-v>` `G` `d`.',
  },
}

function room.build(ctx)
  local buf = ctx.main(barred(), { name = 'The Barred Window' })
  ctx.after_layout = function(win)
    vim.api.nvim_win_call(win, function()
      vim.fn.matchadd('EscapeVimBars', '[|═]', 20)
      vim.fn.matchadd('EscapeVimArt', '█', 10)
      vim.fn.matchadd('EscapeVimDim', '[┌┐└┘─│]', 10)
    end)
    vim.api.nvim_win_set_cursor(win, { 1, 0 })
  end
  require('escape_vim.rooms.kinds').watch(ctx, buf, function(lines)
    return util.same(lines, CLEAN)
  end)
end

return room
