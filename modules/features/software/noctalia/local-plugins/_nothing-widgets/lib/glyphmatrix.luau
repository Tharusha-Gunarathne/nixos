--!strict
-- The round 25x25 Glyph Matrix, ported from Nothing KDE's matrix.js
-- (GPL-3.0). A frame is 625 values row by row: 0 off, 1 on, 2 accent.
local M = {}
M.SIZE = 25

function M.inside(x: number, y: number): boolean
  local dx, dy = x + 0.5 - M.SIZE / 2, y + 0.5 - M.SIZE / 2
  return dx * dx + dy * dy <= (M.SIZE / 2) ^ 2
end

local function empty(): { number }
  return table.create(M.SIZE * M.SIZE, 0)
end

local DIGITS: { [string]: { string } } = {
  ["0"] = { "###", "#.#", "#.#", "#.#", "###" }, ["1"] = { ".#.", "##.", ".#.", ".#.", "###" },
  ["2"] = { "###", "..#", "###", "#..", "###" }, ["3"] = { "###", "..#", ".##", "..#", "###" },
  ["4"] = { "#.#", "#.#", "###", "..#", "..#" }, ["5"] = { "###", "#..", "###", "..#", "###" },
  ["6"] = { "###", "#..", "###", "#.#", "###" }, ["7"] = { "###", "..#", "..#", "..#", "..#" },
  ["8"] = { "###", "#.#", "###", "#.#", "###" }, ["9"] = { "###", "#.#", "###", "..#", "###" },
}

local function put(f: { number }, x: number, y: number, v: number)
  if x >= 0 and y >= 0 and x < M.SIZE and y < M.SIZE then
    local i = y * M.SIZE + x + 1
    if f[i] ~= 2 then f[i] = math.max(f[i], v) end
  end
end

-- Hours over minutes at twice the digit size; the second runs round the edge.
function M.clock(hour: number, minute: number, second: number, use24: boolean): { number }
  local f = empty()
  local h = hour
  if not use24 then
    h = hour % 12
    if h == 0 then h = 12 end
  end
  local text = { string.format("%02d", h), string.format("%02d", minute) }
  for row = 0, 1 do
    for d = 0, 1 do
      local g = DIGITS[string.sub(text[row + 1], d + 1, d + 1)]
      for gy = 0, 4 do
        for gx = 0, 2 do
          if string.sub(g[gy + 1], gx + 1, gx + 1) == "#" then
            local x0, y0 = 6 + d * 7 + gx * 2, 2 + row * 11 + gy * 2
            put(f, x0, y0, 1); put(f, x0 + 1, y0, 1); put(f, x0, y0 + 1, 1); put(f, x0 + 1, y0 + 1, 1)
          end
        end
      end
    end
  end
  local a = second / 60 * 2 * math.pi - math.pi / 2
  local sx = math.floor(12 + math.cos(a) * 11.6 + 0.5)
  local sy = math.floor(12 + math.sin(a) * 11.6 + 0.5)
  if M.inside(sx, sy) then f[sy * M.SIZE + sx + 1] = 2 end
  return f
end

local SMILEY = {
  ".........................",
  ".........................",
  ".........................",
  ".........................",
  ".........................",
  ".........................",
  ".......#.........#.......",
  "......###.......###......",
  ".......#.........#.......",
  ".........................",
  ".........................",
  ".........................",
  ".........................",
  ".....#.............#.....",
  "......#...........#......",
  ".......#.........#.......",
  "........#########........",
  ".........................",
  ".........................",
  ".........................",
  "............+............",
  ".........................",
  ".........................",
  ".........................",
  ".........................",
}

function M.smiley(): { number }
  local f = empty()
  for y = 0, M.SIZE - 1 do
    local line = SMILEY[y + 1]
    for x = 0, M.SIZE - 1 do
      local c = string.sub(line, x + 1, x + 1)
      if c == "#" then f[y * M.SIZE + x + 1] = 1 elseif c == "+" then f[y * M.SIZE + x + 1] = 2 end
    end
  end
  return f
end

return M
