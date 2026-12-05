--!nonstrict
-- Nothing design tokens and building blocks shared by every widget.
-- Colours are Noctalia palette roles so the shell recolours them live.
local M = {}

local STATIC = {
  pad = 16, gap = 10,
  cardFill = "surface_container", cardBorder = "outline_variant",
  fg = "on_surface", dim = "on_surface_variant", danger = "error",
}

-- The shell API; tests substitute a stub with setHost (module globals are
-- not shared with the test script in the Luau CLI).
local host = nil
function M.setHost(h) host = h end
local function api()
  return host or noctalia
end

local function config(key)
  local n = api()
  return n and n.getConfig and n.getConfig(key) or nil
end

-- accent and radius are per-widget settings (accent_color, corner_radius),
-- read live so a change in the widget's settings applies on the next render.
M.TOKENS = setmetatable({}, {
  __index = function(_, k)
    if k == "accent" then
      local c = config("accent_color")
      return (type(c) == "string" and c ~= "") and c or "primary"
    elseif k == "radius" then
      local r = tonumber(config("corner_radius"))
      return r and math.clamp(r, 0, 60) or 24
    end
    return STATIC[k]
  end,
})

-- A colour setting may hold a palette role or a hex value; Pillow needs hex.
function M.hex(colour: string, fallback: string?): string
  if string.sub(colour, 1, 1) == "#" then return colour end
  local n = api()
  return (n and n.getColor and n.getColor(colour)) or fallback or "#ffffff"
end

-- Fonts load lazily: noctalia.loadFont needs the shell runtime.
local loaded = nil
function M.fonts()
  if loaded then return loaded end
  local function load(file, fallback)
    return noctalia.loadFont("fonts/" .. file) or fallback
  end
  loaded = {
    dots = load("NothingDots.ttf", "monospace"),
    dotsLight = load("NothingDotsLight.ttf", "monospace"),
    serif = load("NothingSerif.ttf", "serif"),
    serifLight = load("NothingSerifLight.ttf", "serif"),
    sans = load("SpaceGrotesk.ttf", "sans-serif"),
  }
  return loaded
end

-- Uniform scale that fits a design-size layout into the widget box.
function M.scale(boxW: number, boxH: number, designW: number, designH: number): number
  if designW <= 0 or designH <= 0 or boxW <= 0 or boxH <= 0 then return 1 end
  local s = math.min(boxW / designW, boxH / designH)
  return math.clamp(s, 0.4, 3)
end

-- Upper-case with wide tracking (Nothing captions).
function M.track(text: string, spaces: number?): string
  local n = spaces or 1
  local out = {}
  for _, cp in utf8.codes(string.upper(text)) do
    table.insert(out, utf8.char(cp))
  end
  return table.concat(out, string.rep(" ", n))
end

function M.card(props, children)
  local p = table.clone(props or {})
  p.fill = p.fill or M.TOKENS.cardFill
  p.radius = p.radius or M.TOKENS.radius
  p.padding = p.padding or M.TOKENS.pad
  p.gap = p.gap or M.TOKENS.gap
  if p.border == nil then
    p.border = M.TOKENS.cardBorder
    p.borderWidth = p.borderWidth or 1
  end
  return ui.column(p, children or {})
end

function M.caption(text: string, size: number?, color: string?, key: string?)
  return ui.label({ key = key, text = M.track(text, 0), fontSize = size or 11,
    fontFamily = M.fonts().sans, color = color or M.TOKENS.dim, fontWeight = "medium" })
end

function M.dotText(text: string, size: number, color: string?, key: string?)
  return ui.label({ key = key, text = text, fontSize = size,
    fontFamily = M.fonts().dots, color = color or M.TOKENS.fg, baseline = "inkCentered" })
end

-- Row of round dots; the first round(fraction*dots) take the accent.
function M.dotBar(fraction: number, dots: number, dotPx: number, color: string?, key: string?)
  local on = math.floor(math.clamp(fraction, 0, 1) * dots + 0.5)
  local cells = {}
  for i = 1, dots do
    table.insert(cells, ui.box({ key = "d" .. i, width = dotPx, height = dotPx, radius = dotPx / 2,
      fill = i <= on and (color or M.TOKENS.accent) or M.TOKENS.fg,
      opacity = i <= on and 1 or 0.15 }))
  end
  return ui.row({ key = key, gap = math.max(1, dotPx * 0.6), align = "center" }, cells)
end

-- Grid of dots. cells[r][c] is a number; colourFor(v) -> (role, opacity) or nil to hide.
function M.dotGrid(cells, dotPx: number, gap: number, colourFor, key: string?)
  local rows = {}
  for r, line in cells do
    local items = {}
    for c, v in line do
      local role, alpha = colourFor(v)
      table.insert(items, ui.box({ key = "c" .. c, width = dotPx, height = dotPx,
        radius = dotPx / 2, fill = role or M.TOKENS.fg, opacity = role and (alpha or 1) or 0 }))
    end
    table.insert(rows, ui.row({ key = "r" .. r, gap = gap }, items))
  end
  return ui.column({ key = key, gap = gap }, rows)
end

-- Round filled button in the widget's accent (ui.button's "primary" variant
-- would always use the theme primary, ignoring accent_color).
function M.accentButton(key: string, glyph: string, onClick)
  return ui.column({ key = key, width = 34, height = 34, radius = 17, fill = M.TOKENS.accent,
    align = "center", justify = "center", onClick = onClick }, {
    ui.glyph({ key = "g", name = glyph, size = 16, color = "surface" }),
  })
end

return M
