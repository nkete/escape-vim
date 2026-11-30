local M = {}

--- Deterministic Park–Miller PRNG, so generated rooms look the same on every machine.
---@return fun(n: integer): integer  returns 1..n
function M.rng(seed)
  local s = seed % 2147483647
  if s <= 0 then
    s = s + 2147483646
  end
  return function(n)
    s = (s * 16807) % 2147483647
    return (s % n) + 1
  end
end

--- Light anti-spoiler encoding for letters stored in the source.
function M.rot13(str)
  return (str:gsub('%a', function(c)
    local base = c:match('%l') and 97 or 65
    return string.char((c:byte() - base + 13) % 26 + base)
  end))
end

--- Strip trailing whitespace on every line and trailing blank lines.
function M.normalize(lines)
  local out = {}
  for i, l in ipairs(lines) do
    out[i] = (l:gsub('%s+$', ''))
  end
  while #out > 0 and out[#out] == '' do
    table.remove(out)
  end
  return out
end

function M.same(a, b)
  a, b = M.normalize(a), M.normalize(b)
  if #a ~= #b then
    return false
  end
  for i = 1, #a do
    if a[i] ~= b[i] then
      return false
    end
  end
  return true
end

function M.ordinal(n)
  return ({ '1st', '2nd', '3rd', '4th', '5th', '6th', '7th' })[n] or (n .. 'th')
end

function M.clock(sec)
  sec = math.max(0, math.floor(sec))
  local h, m, s = math.floor(sec / 3600), math.floor(sec / 60) % 60, sec % 60
  if h > 0 then
    return string.format('%d:%02d:%02d', h, m, s)
  end
  return string.format('%02d:%02d', m, s)
end

function M.chars(s)
  return vim.fn.split(s, '\\zs')
end

function M.width(s)
  return vim.fn.strdisplaywidth(s)
end

--- Pad (or centre) a string to a display width.
function M.pad(s, w, align)
  local gap = w - M.width(s)
  if gap <= 0 then
    return s
  end
  if align == 'center' then
    local l = math.floor(gap / 2)
    return string.rep(' ', l) .. s .. string.rep(' ', gap - l)
  elseif align == 'right' then
    return string.rep(' ', gap) .. s
  end
  return s .. string.rep(' ', gap)
end

return M
