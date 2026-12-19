--!nonstrict
-- Glyph Matrix (upstream "glyphmatrix"): the round 25x25 dot matrix of a
-- Nothing phone, showing a clock (second dot in the accent) or a smiley.
local style = require("./lib/style.luau")
local gm = require("./lib/glyphmatrix.luau")

local DOT, GAP = 6, 2

function update()
  local mode = noctalia.getConfig("mode") or "clock"
  local frame
  if mode == "smiley" then
    frame = gm.smiley()
  else
    local now = os.time()
    frame = gm.clock(tonumber(noctalia.formatTime("%H", now)) or 0, tonumber(noctalia.formatTime("%M", now)) or 0,
      tonumber(noctalia.formatTime("%S", now)) or 0, noctalia.getConfig("use_24h") ~= false)
  end
  desktopWidget.setWantsSecondTicks(mode ~= "smiley")
  local cells = {}
  for y = 0, gm.SIZE - 1 do
    local row = {}
    for x = 0, gm.SIZE - 1 do
      row[x + 1] = gm.inside(x, y) and frame[y * gm.SIZE + x + 1] or -1
    end
    cells[y + 1] = row
  end
  local side = gm.SIZE * DOT + (gm.SIZE - 1) * GAP + 24
  desktopWidget.render(ui.column({ key = "disc", width = side, height = side, radius = side / 2,
    fill = "surface", border = style.TOKENS.cardBorder, borderWidth = 1, align = "center", justify = "center" }, {
    style.dotGrid(cells, DOT, GAP, function(v)
      if v < 0 then return nil end
      if v == 2 then return style.TOKENS.accent, 1 end
      if v > 0 then return style.TOKENS.fg, 1 end
      return style.TOKENS.fg, 0.1
    end, "m"),
  }))
end

update()
