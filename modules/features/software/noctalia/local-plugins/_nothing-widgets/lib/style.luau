--!nonstrict
-- Nothing design tokens and building blocks shared by every widget.
-- Colours are Noctalia palette roles so the shell recolours them live.
local M = {}

M.TOKENS = {
  radius = 24, pad = 16, gap = 10,
  cardFill = "surface_container", cardBorder = "outline_variant",
  fg = "on_surface", dim = "on_surface_variant",
  accent = "primary", danger = "error",
}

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

return M
