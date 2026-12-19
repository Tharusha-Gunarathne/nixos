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
-- F1 quantize: ring values that light the same number of dots share a key
local a = render.normalize({ kind = "ring", value = 0.51, dots = 36, size = 64, colours = {} })
local b = render.normalize({ kind = "ring", value = 0.50, dots = 36, size = 64, colours = {} })
T.eq(render.cacheKey(a), render.cacheKey(b), "0.50 and 0.51 both light 18 of 36 dots: same key")
local c = render.normalize({ kind = "ring", value = 0.60, dots = 36, size = 64, colours = {} })
T.ok(render.cacheKey(a) ~= render.cacheKey(c), "more dots lit: new key")
T.eq(render.normalize({ kind = "analog", hour = 3, minute = 7, colours = {} }).minute, 7, "non-ring specs untouched")
-- F2 stale files: everything for this key except the current file
local files = { "i1-ring-cpu-aaaa.png", "i1-ring-cpu-bbbb.png", "i1-ring-mem-cccc.png", "i2-ring-cpu-dddd.png", "github.json" }
local stale = render.stale(files, "ring-cpu", "i1-ring-cpu-bbbb.png")
table.sort(stale)
T.eq(#stale, 2, "old cpu rings of any instance are stale")
T.eq(stale[1], "i1-ring-cpu-aaaa.png", "older file of this instance")
T.eq(stale[2], "i2-ring-cpu-dddd.png", "file from a previous session")
-- F4 instance: each script load gets its own token, not the shared "w"
T.ok(render.INSTANCE ~= "w" and string.match(render.INSTANCE, "^[0-9a-f]+$") ~= nil, "random hex instance")
-- paletteSignature: changes when a used role's colour or a colour setting changes
do
  local colours = { primary = "#ff0000", outline_variant = "#333333" }
  local cfg = { accent_color = "primary" }
  local function gc(r) return colours[r] end
  local function cf(k) return cfg[k] end
  local roles = { primary = true, outline_variant = true }
  local a = render.paletteSignature(roles, gc, cf)
  T.eq(a, render.paletteSignature(roles, gc, cf), "same palette same signature")
  colours.primary = "#ffaaaa"
  T.ok(a ~= render.paletteSignature(roles, gc, cf), "theme change changes signature")
  local b = render.paletteSignature(roles, gc, cf)
  cfg.accent_color = "tertiary"
  T.ok(b ~= render.paletteSignature(roles, gc, cf), "accent setting change changes signature")
  colours.unused = "#000000"
  local c = render.paletteSignature(roles, gc, cf)
  colours.unused = "#ffffff"
  T.eq(c, render.paletteSignature(roles, gc, cf), "roles not baked into PNGs are ignored")
end
T.done("render_test")
