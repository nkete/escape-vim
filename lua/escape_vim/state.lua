-- Progress, stats and persistence.
local M = {}

M.data = nil
local mark = os.time()

local function defaults()
  return {
    version = 1,
    room = 1,
    solved = {},
    letters = {},
    hints = {},
    keys = {},
    attempts = 0,
    forced_exits = 0,
    elapsed = 0,
    running = false,
    greet = false,
    escaped = false,
  }
end

function M.paths()
  local dir = vim.env.ESCAPE_VIM_STATE_DIR
  if not dir or dir == '' then
    dir = vim.fn.stdpath('state') .. '/escape-vim'
  end
  return {
    dir = dir,
    file = dir .. '/progress.json',
    cert = dir .. '/certificate.txt',
    marker = dir .. '/escaped',
  }
end

function M.load()
  local p = M.paths()
  vim.fn.mkdir(p.dir, 'p')
  local data = defaults()
  local f = io.open(p.file, 'r')
  if f then
    local ok, decoded = pcall(vim.json.decode, f:read('*a'))
    f:close()
    if ok and type(decoded) == 'table' then
      for k, v in pairs(decoded) do
        if v ~= vim.NIL then
          data[k] = v
        end
      end
    end
  end
  M.data = data
  mark = os.time()
  return data
end

--- Seconds spent inside, across sessions.
function M.elapsed()
  local d = M.data
  if d.final_elapsed then
    return d.final_elapsed
  end
  return d.elapsed + (os.time() - mark)
end

function M.save()
  local d = M.data
  if not d then
    return
  end
  local now = os.time()
  d.elapsed = d.elapsed + (now - mark)
  mark = now
  local p = M.paths()
  vim.fn.mkdir(p.dir, 'p')
  local f = io.open(p.file, 'w')
  if f then
    f:write(vim.json.encode(d))
    f:close()
  end
end

function M.wipe()
  local p = M.paths()
  os.remove(p.file)
  os.remove(p.cert)
  os.remove(p.marker)
end

function M.total(field)
  local n = 0
  for _, v in pairs(M.data[field] or {}) do
    n = n + v
  end
  return n
end

return M
