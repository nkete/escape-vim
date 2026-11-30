-- Room 7: the last door. Speak the word of power as an Ex command.
local api = vim.api
local util = require('escape_vim.util')

local W = 31

local function door(letters)
  local function row(s)
    return '            ║' .. util.pad(s, W, 'center') .. '║'
  end
  return {
    '',
    '            ╔' .. string.rep('═', W) .. '╗',
    row(''),
    row('THE  LAST  DOOR'),
    row(''),
    row(table.concat(letters, '   ')),
    row(''),
    row('speak the word in the'),
    row('language of  Ex'),
    row(''),
    row(string.rep(' ', 24) .. '●'),
    row(''),
    row(''),
    '            ╚' .. string.rep('═', W) .. '╝',
  }
end

--- The door swings open: light floods in from the left.
local function opening(lines, open)
  local out = {}
  for i, line in ipairs(lines) do
    local chars = util.chars(line)
    if i > 2 and i < #lines then
      local lit = math.floor(open * W)
      for c = 14, 13 + lit do
        if chars[c] then
          chars[c] = '░'
        end
      end
    end
    out[i] = table.concat(chars)
  end
  return out
end

local OUTSIDE = {
  '',
  '',
  '              .           *                 .',
  '                   .            .      *',
  '        *                 OUTSIDE',
  '',
  '              The air smells like a fresh shell prompt.',
  '',
  '                        $ _',
  '',
}

local room = {
  id = 'door',
  title = 'The Last Door',
  par = 8,
  narration = {
    '# ROOM 7 · THE LAST DOOR',
    'A heavy door. Six letters glow on it. No handle, no keyhole, only words:',
    '"Speak the word in the language of Ex."',
    '',
    '   Commands that start with `:` are called Ex commands (`:help`, `:Hint`, ...).',
    '   Commands that people invent always start with a Capital letter.',
  },
  hints = {
    'The six letters, in order, spell a word from old theatre scripts. It means "they all leave the stage".',
    'Speaking in the language of Ex means typing the word as a command: a colon, then the word, then <Enter>.',
    'Type `:Exeunt` and press <Enter>.',
  },
}

function room.build(ctx)
  local slots = table.concat(ctx.letters(), '   ')
  local lines = door(ctx.letters())
  local buf = ctx.main(lines, { name = 'The Last Door', modifiable = false })
  for i, l in ipairs(lines) do
    local s = l:find(slots, 1, true)
    if s then
      api.nvim_buf_set_extmark(buf, ctx.ns, i - 1, s - 1, { end_col = s - 1 + #slots, hl_group = 'EscapeVimDoor' })
    end
  end

  function ctx.animate(done)
    local frames = { 0.15, 0.35, 0.6, 0.85, 1 }
    local i = 0
    local function show(content, hl)
      if not api.nvim_buf_is_valid(buf) then
        return
      end
      vim.bo[buf].modifiable = true
      api.nvim_buf_set_lines(buf, 0, -1, false, content)
      vim.bo[buf].modifiable = false
      api.nvim_buf_clear_namespace(buf, ctx.ns, 0, -1)
      if hl then
        for r = 0, #content - 1 do
          api.nvim_buf_set_extmark(buf, ctx.ns, r, 0, { end_row = r + 1, hl_group = hl, hl_eol = false })
        end
      end
      vim.cmd('redraw')
    end
    local function step()
      i = i + 1
      if i <= #frames then
        show(opening(lines, frames[i]), 'EscapeVimLight')
        vim.defer_fn(step, 280)
      elseif i == #frames + 1 then
        show(OUTSIDE, 'EscapeVimLight')
        ctx.say('The door swings open.', 'EscapeVimGood')
        vim.defer_fn(step, 1600)
      else
        done()
      end
    end
    step()
  end
end

return room
