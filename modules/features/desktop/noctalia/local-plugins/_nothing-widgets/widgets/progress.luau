--!nonstrict
-- Progress (upstream "progress"): the year as a dotted ring with % and day.
local style = require("./lib/style.luau")
local render = require("./lib/render.luau")
local tf = require("./lib/timefmt.luau")

local SIZE = 170

local draw
draw = function()
  local now = os.time()
  local yday = tonumber(noctalia.formatTime("%j", now)) or 1
  local year = tonumber(noctalia.formatTime("%Y", now)) or 2026
  local frac = tf.dayOfYearFraction(yday, year)
  desktopWidget.render(style.card({ key = "card", align = "center", justify = "center" }, {
    ui.column({ key = "stack", gap = -SIZE, align = "center" }, {
      render.image({ key = "year", kind = "ring", size = SIZE, dots = 48, value = frac,
        colours = { on = style.TOKENS.accent, off = "outline_variant" } }, function() draw() end),
      ui.column({ key = "c", width = SIZE, height = SIZE, align = "center", justify = "center", gap = 4 }, {
        style.dotText(math.floor(frac * 100 + 0.5) .. "%", 30, style.TOKENS.fg, "pct"),
        style.caption("DAY " .. yday, 11, style.TOKENS.dim, "day"),
        style.caption(tostring(year), 11, style.TOKENS.dim, "year"),
      }),
    }),
  }))
end

-- Redraw every 10 min, or within ~2 s of a palette change.
local lastDraw = -math.huge
function update()
  local now = os.time()
  if now - lastDraw >= 600 or render.paletteChanged() then
    lastDraw = now
    draw()
  end
end

noctalia.setUpdateInterval(render.PALETTE_TICK_MS)
update()
