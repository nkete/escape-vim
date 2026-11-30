-- Room 3: a scavenger hunt through 300 lines. Teaches :N / NG, /search, n, G, gg.
local api = vim.api
local util = require('escape_vim.util')

local TOTAL = 300

local CONTAINERS = { 'A crate of', 'A box of', 'A jar of', 'A sack of', 'A drawer of', 'A stack of', 'A bundle of', 'A tin of', 'A pile of', 'A basket of' }
local ADJECTIVES = { 'bent', 'dusty', 'forgotten', 'rusty', 'unlabelled', 'mismatched', 'broken', 'yellowed', 'tangled', 'cracked', 'faded', 'sticky' }
local THINGS = { 'brass keys', 'cursors', 'semicolons', 'escape keys', 'swap files', 'keyboards', 'modelines', 'tab characters', 'registers', 'undo trees', 'punch cards', 'manuals' }
local STATES = { 'slightly damp', 'still warm', 'humming quietly', 'smelling of coffee', "labelled 'do not open'", 'covered in dust', 'sorted by colour', 'half eaten', 'neatly folded', 'ticking' }

local SPECIAL = {
  [1] = 'THE ARCHIVE · a catalogue of everything ever left behind in Vim',
  [37] = 'A moth-eaten coat. The pockets are empty.',
  [120] = 'An index card, nailed to the shelf. In red ink: "follow the little grey wings."',
  [150] = 'A moth, asleep on a stack of manuals.',
  [188] = 'A jar of moths, glowing faintly.',
  [231] = 'A single moth guards a scrap of paper: "the rest is at the very bottom."',
  [266] = 'A trail of moth dust that leads nowhere.',
  [TOTAL] = 'The last shelf. Someone scratched an arrow into the wood, pointing up: "back to the top."',
}

local function generate()
  local rnd = util.rng(1987)
  local lines = {}
  for i = 1, TOTAL do
    lines[i] = SPECIAL[i]
      or ('%s %s %s, %s.'):format(CONTAINERS[rnd(#CONTAINERS)], ADJECTIVES[rnd(#ADJECTIVES)], THINGS[rnd(#THINGS)], STATES[rnd(#STATES)])
  end
  return lines
end

local STEPS = {
  { line = 120, text = 'Go to line 120: type `:120` and press <Enter>  (or type `120G`).', found = 'An index card on line 120: "follow the little grey wings."' },
  { line = 231, text = { 'Search for moths: type `/moth` and press <Enter>.', '  Press `n` for the next match. The note is at the 3rd moth after line 120.' }, found = 'The third moth guards a scrap of paper: "the rest is at the very bottom."' },
  { line = TOTAL, text = 'Jump to the very last line: press `G`.', found = 'The last shelf. An arrow points up.' },
  { line = 1, text = 'Back to the very top: press `gg`.', found = 'Back at the top. Something is tucked under the catalogue title...' },
}

local INTRO = {
  '# ROOM 3 · THE ARCHIVE',
  'Three hundred shelves of things people left behind in Vim. Somewhere in',
  'here is a letter. Scrolling line by line would take all day: jump instead.',
  'Each new clue appears when you find the previous one.',
  '',
}

local function narration(step)
  local lines = vim.deepcopy(INTRO)
  for i, s in ipairs(STEPS) do
    if i < step then
      table.insert(lines, '+    ✓ ' .. s.found)
    elseif i == step then
      local text = type(s.text) == 'table' and s.text or { s.text }
      for j, t in ipairs(text) do
        table.insert(lines, (j == 1 and '   ▸ ' or '     ') .. t)
      end
    end
  end
  return lines
end

local room = {
  id = 'archive',
  title = 'The Archive',
  par = 20,
  letter = { pos = 4, enc = 'H' },
  reveal = 'Pressed between the pages of the catalogue: a dried flower and a note.',
  narration = narration(1),
  steps = STEPS,
  hints = {
    'Each clue tells you exactly which keys to press. Commands that start with `:` or `/` need <Enter> at the end.',
    'After `/moth` and <Enter>, the cursor jumps to the next "moth". `n` jumps to the following one, `N` goes back.',
    'Type `:120` <Enter>, then `/moth` <Enter>, `n`, `n`, then `G`, then `gg`.',
  },
}

function room.build(ctx)
  local buf = ctx.main(generate(), { name = 'The Archive', modifiable = false, number = true, cursorline = true })
  local step = 1
  ctx.on('CursorMoved', {
    buffer = buf,
    callback = function()
      local s = STEPS[step]
      if not s or api.nvim_win_get_cursor(0)[1] ~= s.line then
        return
      end
      api.nvim_buf_set_extmark(buf, ctx.ns, s.line - 1, 0, { line_hl_group = 'EscapeVimGood', priority = 50 })
      step = step + 1
      ctx.narrate(narration(step))
      if step > #STEPS then
        ctx.solve()
      else
        ctx.say('✓ ' .. s.found, 'EscapeVimGood')
      end
    end,
  })
end

return room
