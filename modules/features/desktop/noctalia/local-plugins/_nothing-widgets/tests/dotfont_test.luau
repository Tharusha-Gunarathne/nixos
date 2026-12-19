local T = require("./t.luau")
local dotfont = require("../lib/dotfont.luau")
-- digit_eight
local g = dotfont.toGrid("8")
T.eq(#g, 7, "7 rows")
T.eq(#g[1], 5, "5 columns for one glyph")
local row = table.concat((function() local r = {} for i, v in g[1] do r[i] = v and "1" or "0" end return r end)())
T.eq(row, "01110", "top row of 8")
-- two glyphs = 5 + 1 gap + 5
T.eq(#dotfont.toGrid("88")[1], 11, "glyph gap column")
-- unknown_blank
local u = dotfont.toGrid("~")
local any = false
for _, r in u do for _, v in r do any = any or v end end
T.eq(any, false, "unknown char is blank")
T.eq(#u[1], 5, "unknown char keeps width")
-- case-insensitive letters
T.eq(table.concat((function() local r = {} for i, v in dotfont.toGrid("a")[4] do r[i] = v and "1" or "0" end return r end)()),
     table.concat((function() local r = {} for i, v in dotfont.toGrid("A")[4] do r[i] = v and "1" or "0" end return r end)()), "lowercase maps to upper")
T.done("dotfont_test")
