--!nonstrict
-- Devices (upstream "Nothing KDE — Devices"): battery ring per device for
-- this computer, Bluetooth devices and KDE Connect phones.
local style = require("./lib/style.luau")
local render = require("./lib/render.luau")

local PYTHON = "@python@"
local RING = 64
local MAX_PER_ROW = 4
local CELL_W, CELL_H = RING + 36, RING + 24 -- ring + gap + one caption line
local COL_GAP, ROW_GAP = 14, 12
local ICONS = {
  laptop = "device-laptop", phone = "device-mobile", headphones = "headphones",
  earbuds = "device-airpods", mouse = "mouse", keyboard = "keyboard", other = "bluetooth",
}

local devices = nil -- nil until the first read finishes
local busy = false
local draw -- forward declaration; rings redraw (not re-poll) when their PNG lands

local function shortName(name: string): string
  if utf8.len(name) and utf8.len(name) > 14 then
    return string.sub(name, 1, utf8.offset(name, 14) - 1) .. "…"
  end
  return name
end

local function deviceCell(d)
  local low = d.percent <= 20 and not d.charging
  local ring = render.image({ key = "ring-" .. d.id, kind = "ring", size = RING, dots = 36,
    value = d.percent / 100,
    colours = { on = low and style.TOKENS.danger or style.TOKENS.accent, off = "outline_variant" },
  }, function() draw() end)
  local centre = ui.column({ key = "centre", height = RING, width = RING, align = "center",
    justify = "center", gap = 2 }, {
    style.dotText(d.percent .. "%", 15, style.TOKENS.fg, "pct"),
    ui.row({ key = "icons", gap = 2, align = "center" }, {
      ui.glyph({ key = "kind", name = ICONS[d.kind] or "bluetooth", size = 12, color = style.TOKENS.dim }),
      ui.glyph({ key = "bolt", name = "bolt", size = 11, color = style.TOKENS.accent, visible = d.charging }),
    }),
  })
  return ui.column({ key = d.id, align = "center", gap = 6, width = CELL_W, height = CELL_H }, {
    ui.column({ key = "stack", gap = -RING, align = "center" }, { ring, centre }),
    style.caption(shortName(d.name), 10, style.TOKENS.dim, "name"),
  })
end

-- The body is sized for max(slots, #devices) cells, so a device that
-- disconnects (or the loading / empty state) leaves the card the same size;
-- the cells present stay centred in it.
local function body(children)
  local slots = math.clamp(noctalia.getConfig("slots") or 2, 1, 8)
  local n = math.max(slots, devices and #devices or 0)
  local cols = math.min(MAX_PER_ROW, n)
  local rows = math.ceil(n / MAX_PER_ROW)
  return ui.column({ key = "body", width = cols * CELL_W + (cols - 1) * COL_GAP,
    height = rows * CELL_H + (rows - 1) * ROW_GAP, gap = ROW_GAP, align = "center", justify = "center" }, children)
end

draw = function()
  if devices == nil or #devices == 0 then
    desktopWidget.render(style.card({ key = "card", align = "center", justify = "center" }, {
      body({ style.caption(devices == nil and "DEVICES" or "NO DEVICES", 11, style.TOKENS.dim, "msg") }),
    }))
    return
  end
  local rows, row = {}, {}
  for i, d in devices do
    table.insert(row, deviceCell(d))
    if #row == MAX_PER_ROW or i == #devices then
      table.insert(rows, ui.row({ key = "row" .. #rows, gap = COL_GAP, justify = "center" }, row))
      row = {}
    end
  end
  desktopWidget.render(style.card({ key = "card", align = "center", justify = "center" }, { body(rows) }))
end

local function poll()
  if busy then return end
  busy = true
  local started = noctalia.runAsync({ PYTHON, "-I", noctalia.pluginDir() .. "/devices.py" }, function(r)
    busy = false
    if r.exitCode == 0 then
      local ok, list = pcall(noctalia.json.decode, r.stdout)
      if ok and type(list) == "table" then devices = list end
    end
    draw()
  end, 15000)
  if not started then busy = false end
end

-- The tick is short so a theme change recolours the ring PNGs within ~2 s;
-- devices.py still runs only every poll_seconds.
local lastPoll = -math.huge
function update()
  local now = os.time()
  if now - lastPoll >= math.max(15, noctalia.getConfig("poll_seconds") or 60) then
    lastPoll = now
    poll()
    draw()
  elseif render.paletteChanged() then
    draw()
  end
end

noctalia.setUpdateInterval(render.PALETTE_TICK_MS)
update()
