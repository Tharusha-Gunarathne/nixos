--!nonstrict
-- Analog clock (upstream "clock-analog"): face drawn by render.py, redrawn
-- once a minute (or when the palette changes).
local style = require("./lib/style.luau")
local render = require("./lib/render.luau")

local SIZE = 180

function update()
  local now = os.time()
  desktopWidget.render(ui.column({ key = "wrap", align = "center", justify = "center" }, {
    render.image({ key = "face", kind = "analog", size = SIZE,
      hour = tonumber(noctalia.formatTime("%H", now)) or 0,
      minute = tonumber(noctalia.formatTime("%M", now)) or 0,
      colours = { face = style.TOKENS.cardColor, ticks = style.TOKENS.dim,
        hands = style.TOKENS.fg, accent = style.TOKENS.accent },
    }, function() update() end),
  }))
end

noctalia.setUpdateInterval(15000)
update()
