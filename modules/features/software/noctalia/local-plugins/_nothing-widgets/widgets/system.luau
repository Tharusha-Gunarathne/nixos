--!nonstrict
-- System (upstream "system"): CPU and memory dotted rings, optional GPU,
-- CPU temperature and network down/up. GPU sampling is requested only when
-- show_gpu is on, so a sleeping dGPU is never woken.
local style = require("./lib/style.luau")
local render = require("./lib/render.luau")
local units = require("./lib/units.luau")

local RING = 76
local STAT_W = 64 -- fixed per footer stat, so "9 K" vs "104 K" never resizes the card
local draw

local function gauge(key, label, pct)
  local ring = render.image({ key = "ring-" .. key, kind = "ring", size = RING, dots = 32,
    value = (pct or 0) / 100,
    colours = { on = style.TOKENS.accent, off = "outline_variant" } }, function() draw() end)
  return ui.column({ key = key, align = "center", gap = 6 }, {
    ui.column({ key = "stack", gap = -RING, align = "center" }, {
      ring,
      ui.column({ key = "c", width = RING, height = RING, align = "center", justify = "center" }, {
        style.dotText(units.pct(pct), 17, style.TOKENS.fg, "v"),
      }),
    }),
    style.caption(label, 10, style.TOKENS.dim, "l"),
  })
end

local gpuOn = false

draw = function()
  local wantGpu = noctalia.getConfig("show_gpu") == true
  if wantGpu ~= gpuOn then
    noctalia.setGpuMonitoring(wantGpu)
    gpuOn = wantGpu
  end
  -- Monitor off: the same rings and footer showing "--", so the card keeps
  -- its size instead of collapsing to a caption.
  local s = noctalia.systemStats() or { cpu = {}, ram = {}, net = {} }
  local gauges = { gauge("cpu", "CPU", s.cpu.usagePercent), gauge("mem", "MEMORY", s.ram.usagePercent) }
  if wantGpu then
    table.insert(gauges, gauge("gpu", "GPU", s.gpu and s.gpu.usagePercent))
  end
  local temp = s.cpu.tempC and string.format("%d°", math.floor(s.cpu.tempC + 0.5)) or "--"
  local foot = ui.row({ key = "foot", gap = 6, align = "center", justify = "center" }, {
    ui.row({ key = "t", width = STAT_W, gap = 3, align = "center", justify = "center" }, {
      ui.glyph({ key = "g", name = "temperature", size = 12, color = style.TOKENS.accent }),
      style.dotText(temp, 12, style.TOKENS.fg, "v"),
    }),
    ui.row({ key = "rx", width = STAT_W, gap = 3, align = "center", justify = "center" }, {
      ui.glyph({ key = "g", name = "arrow-down", size = 12, color = style.TOKENS.accent }),
      style.dotText(s.net.rxBytesPerSec and units.rate(s.net.rxBytesPerSec) or "--", 12, style.TOKENS.fg, "v"),
    }),
    ui.row({ key = "tx", width = STAT_W, gap = 3, align = "center", justify = "center" }, {
      ui.glyph({ key = "g", name = "arrow-up", size = 12, color = style.TOKENS.accent }),
      style.dotText(s.net.txBytesPerSec and units.rate(s.net.txBytesPerSec) or "--", 12, style.TOKENS.fg, "v"),
    }),
  })
  desktopWidget.render(style.card({ key = "card", align = "center", gap = 12 }, {
    ui.row({ key = "gauges", gap = 16, justify = "center" }, gauges), foot,
  }))
end

function update() draw() end

noctalia.setUpdateInterval(2000)
update()
