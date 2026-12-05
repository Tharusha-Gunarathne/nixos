local T = require("./t.luau")
local render = require("../lib/render.luau")
local base = { kind = "ring", value = 0.5, dots = 40, size = 64,
  colours = { on = "#ff0000", off = "#333333" }, instance = "w1" }
local function with(k, v)
  local c = table.clone(base); c.colours = table.clone(base.colours)
  if k == "on" then c.colours.on = v else c[k] = v end
  return c
end
T.eq(render.cacheKey(base), render.cacheKey(with("value", 0.5)), "same spec same key")
-- key_includes_colours
T.ok(render.cacheKey(base) ~= render.cacheKey(with("on", "#00ff00")), "accent change changes key")
-- key_includes_instance
T.ok(render.cacheKey(base) ~= render.cacheKey(with("instance", "w2")), "instance changes key")
T.ok(render.cacheKey(base) ~= render.cacheKey(with("value", 0.75)), "value changes key")
T.ok(string.match(render.cacheKey(base), "^[0-9a-f]+$") ~= nil, "key is hex")
-- key_is_cheap: widgets call cacheKey every tick inside a CPU-budgeted
-- callback, so it must stay linear in the spec size.
local big = table.clone(base); big.values = {}
for i = 1, 64 do big.values[i] = i / 64 end
local t0 = os.clock()
for _ = 1, 200 do render.cacheKey(big) end
T.ok(os.clock() - t0 < 0.25, "200 keys of a 64-value spec under 250 ms (took " .. (os.clock() - t0) .. ")")
T.done("render_test")
