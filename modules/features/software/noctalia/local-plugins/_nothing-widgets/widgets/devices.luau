--!nonstrict
-- Devices (upstream "Nothing KDE — Devices"): battery ring per device for
-- this computer, Bluetooth devices and KDE Connect phones.
local style = require("./lib/style.luau")
local render = require("./lib/render.luau")

local PYTHON = "@python@"
local RING = 64
local MAX_PER_ROW = 4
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
  return ui.column({ key = d.id, align = "center", gap = 6, width = RING + 36 }, {
    ui.column({ key = "stack", gap = -RING, align = "center" }, { ring, centre }),
    style.caption(shortName(d.name), 10, style.TOKENS.dim, "name"),
  })
end

draw = function()
  if devices == nil then
    desktopWidget.render(style.card({ key = "card", align = "center", justify = "center" }, {
      style.caption("DEVICES", 11, style.TOKENS.dim, "title"),
    }))
    return
  end
  if #devices == 0 then
    desktopWidget.render(style.card({ key = "card", align = "center", justify = "center" }, {
      style.caption("NO DEVICES", 11, style.TOKENS.dim, "empty"),
    }))
    return
  end
  local rows, row = {}, {}
  for i, d in devices do
    table.insert(row, deviceCell(d))
    if #row == MAX_PER_ROW or i == #devices then
      table.insert(rows, ui.row({ key = "row" .. #rows, gap = 14, justify = "center" }, row))
      row = {}
    end
  end
  desktopWidget.render(style.card({ key = "card", align = "center", gap = 12 }, rows))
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

function update()
  noctalia.setUpdateInterval(math.max(15, noctalia.getConfig("poll_seconds") or 60) * 1000)
  poll()
  draw()
end

update()
