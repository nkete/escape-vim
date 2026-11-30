-- Room 1: a maze. Teaches h j k l and counts.
local api = vim.api

local MAZE = {
  '#################################',
  '#S      #               #       #',
  '####### # ############# # ##### #',
  '#       #             # #     # #',
  '# ################### # ##### # #',
  '#                   # #     # # #',
  '################### # ##### # # #',
  '#                   #     # #   #',
  '# ####################### # #####',
  '#                         #     D',
  '#################################',
}

local THUDS = {
  'THUD. Walls (#) do not move. Try another direction.',
  'Ouch. Solid stone.',
  'Bonk.',
  'The wall does not care about your feelings.',
  'THUD. Your forehead is starting to look like the wall.',
}

local function cell(r, c)
  local line = MAZE[r]
  if not line or c < 0 or c >= #line then
    return '#'
  end
  return line:sub(c + 1, c + 1)
end

local function wall(r, c)
  return cell(r, c) == '#'
end

local function seg_clear(r1, c1, r2, c2)
  if r1 == r2 then
    for c = math.min(c1, c2), math.max(c1, c2) do
      if wall(r1, c) then
        return false
      end
    end
  else
    for r = math.min(r1, r2), math.max(r1, r2) do
      if wall(r, c1) then
        return false
      end
    end
  end
  return true
end

--- Allow straight moves (and L-shaped ones, when keys were typed faster than the screen updated) through open floor.
local function path_ok(a, b)
  local r1, c1, r2, c2 = a[1], a[2], b[1], b[2]
  if wall(r2, c2) then
    return false
  end
  if r1 == r2 or c1 == c2 then
    return seg_clear(r1, c1, r2, c2)
  end
  return (seg_clear(r1, c1, r1, c2) and seg_clear(r1, c2, r2, c2))
    or (seg_clear(r1, c1, r2, c1) and seg_clear(r2, c1, r2, c2))
end

local room = {
  id = 'cell',
  title = 'The Cell',
  par = 45,
  letter = { pos = 5, enc = 'A' },
  reveal = 'The door creaks open. Something is carved into its frame:',
  maze = MAZE,
  narration = {
    '# ROOM 1 · THE CELL',
    'You wake up on a cold stone floor. The only thing that moves is your cursor.',
    'Walk it to the door `D`. Walls (#) do not move. The arrow keys are rusted shut.',
    '',
    '   `h` ← left     `j` ↓ down     `k` ↑ up     `l` → right',
    '   A number first takes more steps:  `6l` = six steps right,  `2j` = two down.',
  },
  hints = {
    'You are in Normal mode, so letters are commands, not text. Press `l` to step right and `j` to step down.',
    'Count the free spaces in a corridor and type that number before the direction. From the start, `6l` takes you to the end of the first corridor, then `2j` goes down the gap.',
    'The whole way: `6l` `2j` `6h` `2j` `18l` `2j` `18h` `2j` `24l` `2k` `4h` `4k` `12h` `2k` `14l` `4j` `4l` `4j` `5l`',
  },
}

function room.build(ctx)
  local buf = ctx.main(MAZE, { name = 'The Cell', modifiable = false })
  local start
  for r, line in ipairs(MAZE) do
    local c = line:find('S', 1, true)
    if c then
      start = { r, c - 1 }
    end
    local i = 1
    while true do
      local a, b = line:find('#+', i)
      if not a then
        break
      end
      api.nvim_buf_set_extmark(buf, ctx.ns, r - 1, a - 1, { end_col = b, hl_group = 'EscapeVimWall' })
      i = b + 1
    end
    local d = line:find('D', 1, true)
    if d then
      api.nvim_buf_set_extmark(buf, ctx.ns, r - 1, d - 1, { end_col = d, hl_group = 'EscapeVimDoor' })
    end
  end

  local last = { start[1], start[2] }
  local avatar
  local thud_i = 0
  local solved = false
  local function draw_avatar()
    avatar = api.nvim_buf_set_extmark(buf, ctx.ns, last[1] - 1, last[2], {
      id = avatar,
      virt_text = { { '@', 'EscapeVimPlayer' } },
      virt_text_pos = 'overlay',
      priority = 300,
    })
  end
  draw_avatar()

  ctx.after_layout = function(win)
    api.nvim_win_set_cursor(win, last)
  end

  ctx.on('CursorMoved', {
    buffer = buf,
    callback = function()
      if solved then
        return
      end
      local win = api.nvim_get_current_win()
      local pos = api.nvim_win_get_cursor(win)
      if pos[1] == last[1] and pos[2] == last[2] then
        return
      end
      if not path_ok(last, pos) then
        api.nvim_win_set_cursor(win, last)
        thud_i = thud_i % #THUDS + 1
        ctx.say(THUDS[thud_i], 'EscapeVimBad')
        return
      end
      last = { pos[1], pos[2] }
      draw_avatar()
      if cell(pos[1], pos[2]) == 'D' then
        solved = true
        ctx.solve()
      end
    end,
  })
end

return room
