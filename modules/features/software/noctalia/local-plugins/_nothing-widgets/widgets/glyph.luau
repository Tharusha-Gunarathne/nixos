--!nonstrict
-- Glyph (upstream "glyph"): light strips that flash with the beat, like the
-- Nothing Phone's Glyph lights. Each strip follows one band of the spectrum.
local style = require("./lib/style.luau")
local relay = require("./lib/relay.luau")

local spectrum = { active = false, values = {} }

-- Strip shapes (width, height) echo the phone's light layout.
local SHAPES = { { 18, 70 }, { 70, 18 }, { 18, 110 }, { 46, 46 }, { 70, 18 }, { 18, 70 } }

function update()
  local n = math.clamp(noctalia.getConfig("lights") or 4, 1, 6)
  local bands = relay.bands(spectrum.active and spectrum.values or {}, n)
  local strips = {}
  for i = 1, n do
    local w, h = SHAPES[i][1], SHAPES[i][2]
    local energy = spectrum.active and bands[i] or 0
    table.insert(strips, ui.box({ key = "l" .. i, width = w, height = h, radius = math.min(w, h) / 2,
      fill = energy > 0.55 and style.TOKENS.accent or style.TOKENS.fg,
      opacity = 0.15 + 0.85 * energy }))
  end
  desktopWidget.render(style.card({ key = "card", align = "center", justify = "center", fill = "surface",
    minWidth = 180, minHeight = 160 }, {
    ui.row({ key = "lights", gap = 14, align = "center", justify = "center" }, strips),
  }))
end

noctalia.state.watch("spectrum", function(v)
  spectrum = v or { active = false, values = {} }
  update()
end)
noctalia.setUpdateInterval(60000)
update()
