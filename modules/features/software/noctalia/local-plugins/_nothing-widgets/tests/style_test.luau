local T = require("./t.luau")
local style = require("../lib/style.luau")
-- scale_clamps
T.eq(style.scale(10, 10, 200, 200), 0.4, "tiny box clamps to 0.4")
T.eq(style.scale(2000, 2000, 200, 200), 3, "huge box clamps to 3")
T.eq(style.scale(200, 200, 200, 200), 1, "design size is 1")
T.eq(style.scale(400, 100, 200, 200), 0.5, "limited by the tighter axis")
T.done("style_test")
