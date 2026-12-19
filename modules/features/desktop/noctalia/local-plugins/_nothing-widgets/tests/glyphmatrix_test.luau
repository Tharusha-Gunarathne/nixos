local T = require("./t.luau")
local gm = require("../lib/glyphmatrix.luau")
-- circle_mask_count: π·12.5² ≈ 491 cells
local n = 0
for y = 0, 24 do for x = 0, 24 do if gm.inside(x, y) then n += 1 end end end
T.ok(math.abs(n - 489) <= 8, "circle mask ~489 cells (got " .. n .. ")")
T.eq(gm.inside(0, 0), false, "corner outside")
T.eq(gm.inside(12, 12), true, "centre inside")
-- clock at 10:00:00 (24h): seconds dot (accent=2) at the top
local f = gm.clock(10, 0, 0, true)
T.eq(#f, 625, "625 cells")
T.eq(f[0 * 25 + 12 + 1], 2, "second 0 at top centre")
-- the '1' of 10 lights cell x0=6+0*7+1*2=8,y0=2 (middle column of '1' top row)
T.eq(f[2 * 25 + 8 + 1], 1, "first digit drawn")
-- 12h mode: 13:05 shows 01
local g = gm.clock(13, 5, 30, false)
T.eq(g[2 * 25 + 6 + 1], 1, "0 of 01 top-left lit")
-- seconds 30 -> bottom
T.eq(g[24 * 25 + 12 + 1], 2, "second 30 at bottom")
-- smiley has some lit cells and all within the circle
local s = gm.smiley()
local lit, outside = 0, 0
for i = 1, 625 do
  if s[i] > 0 then
    lit += 1
    if not gm.inside((i - 1) % 25, (i - 1) // 25) then outside += 1 end
  end
end
T.ok(lit > 20, "smiley draws")
T.eq(outside, 0, "smiley stays in the circle")
T.done("glyphmatrix_test")
