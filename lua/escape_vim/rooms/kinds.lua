-- Shared room builders.
local util = require('escape_vim.util')

local M = {}

--- Run `check(lines)` whenever the buffer changes in Normal mode or Insert mode ends; solve when it passes.
function M.watch(ctx, buf, check)
  ctx.on({ 'TextChanged', 'InsertLeave' }, {
    buffer = buf,
    callback = function()
      if vim.wo.diff then
        pcall(vim.cmd, 'diffupdate')
      end
      if check(vim.api.nvim_buf_get_lines(buf, 0, -1, false)) then
        ctx.solve()
      end
    end,
  })
end

--- "Make yours look like the target" room, shown side by side in diff mode.
function M.diff(room)
  room.build = function(ctx)
    local buf = ctx.main(room.initial, { name = room.title, label = room.label or 'YOURS' })
    ctx.side(room.target, { name = room.title .. ' (target)' })
    ctx.layout.diff = true
    M.watch(ctx, buf, function(lines)
      return util.same(lines, room.target)
    end)
  end
  return room
end

return M
