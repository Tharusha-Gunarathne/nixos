--!nonstrict
-- Analog clock (upstream "clock-analog"): face drawn by render.py, redrawn
-- once a minute (or when the palette changes).
local style = require("./lib/style.luau")
local render = require("./lib/render.luau")

local SIZE = 180

local draw
draw = function()
  local now = os.time()
  desktopWidget.render(ui.column({ key = "wrap", align = "center", justify = "center" }, {
    render.image({ key = "face", kind = "analog", size = SIZE,
      hour = tonumber(noctalia.formatTime("%H", now)) or 0,
      minute = tonumber(noctalia.formatTime("%M", now)) or 0,
      colours = { face = style.TOKENS.cardColor, ticks = style.TOKENS.dim,
        hands = style.TOKENS.fg, accent = style.TOKENS.accent },
    }, function() draw() end),
  }))
end

-- Redraw when the minute turns or within ~2 s of a palette change.
local lastMinute = nil
function update()
  local minute = noctalia.formatTime("%H%M", os.time())
  if minute ~= lastMinute or render.paletteChanged() then
    lastMinute = minute
    draw()
  end
end

noctalia.setUpdateInterval(render.PALETTE_TICK_MS)
update()
