--!nonstrict
-- Weather (upstream "weather"): condition pill over two circles (temperature
-- and high/low). Reads the Open-Meteo snapshot Noctalia already caches for
-- its own location, so this widget makes no network requests.
local style = require("./lib/style.luau")
local wx = require("./lib/weather.luau")

local function cacheFile()
  local base = noctalia.getenv("XDG_CACHE_HOME")
  if not base or base == "" then base = (noctalia.getenv("HOME") or "") .. "/.cache" end
  return base .. "/noctalia/weather.json"
end

local function circle(key, children)
  return ui.column({ key = key, width = 82, height = 82, radius = math.min(style.TOKENS.radius * 1.7, 41), fill = style.TOKENS.cardFill,
    border = style.TOKENS.cardBorder, borderWidth = 1, align = "center", justify = "center", gap = 2 }, children)
end

function update()
  local text = noctalia.readFile(cacheFile())
  local r = nil
  if text then
    local ok, data = pcall(noctalia.json.decode, text)
    if ok and type(data) == "table" then r = wx.read(data.snapshot) end
  end
  -- No snapshot yet: same pill-and-circles layout with placeholders, so the
  -- widget keeps its size when weather arrives.
  r = r or { glyph = "cloud-off", label = "No weather", temp = "--", hi = "--", lo = "--" }
  local f = style.fonts()
  desktopWidget.render(ui.column({ key = "wx", gap = 8, align = "stretch" }, {
    ui.row({ key = "pill", height = 82, radius = math.min(style.TOKENS.radius * 1.7, 41), fill = style.TOKENS.cardFill, border = style.TOKENS.cardBorder,
      borderWidth = 1, paddingH = 22, gap = 14, align = "center" }, {
      ui.glyph({ key = "icon", name = r.glyph, size = 30, color = style.TOKENS.accent }),
      ui.label({ key = "label", text = r.label, fontSize = 15, fontFamily = f.sans, color = style.TOKENS.fg }),
    }),
    ui.row({ key = "circles", gap = 8, justify = "space_between" }, {
      circle("temp", {
        ui.label({ key = "t", text = r.temp .. "°", fontSize = 26, fontWeight = "light",
          fontFamily = f.sans, color = style.TOKENS.fg }),
      }),
      circle("hilo", {
        ui.label({ key = "hi", text = "↑ " .. r.hi .. "°", fontSize = 13, fontFamily = f.sans, color = style.TOKENS.fg }),
        ui.label({ key = "lo", text = "↓ " .. r.lo .. "°", fontSize = 13, fontFamily = f.sans, color = style.TOKENS.dim }),
      }),
    }),
  }))
end

noctalia.setUpdateInterval(5 * 60 * 1000)
update()
