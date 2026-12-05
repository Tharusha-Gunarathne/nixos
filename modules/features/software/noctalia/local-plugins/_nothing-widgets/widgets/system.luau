--!nonstrict
-- System (upstream "system"): CPU and memory dotted rings, optional GPU,
-- CPU temperature and network down/up. GPU sampling is requested only when
-- show_gpu is on, so a sleeping dGPU is never woken.
local style = require("./lib/style.luau")
local render = require("./lib/render.luau")
local units = require("./lib/units.luau")

local RING = 76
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
  local s = noctalia.systemStats()
  if not s then
    desktopWidget.render(style.card({ key = "card", align = "center", justify = "center" }, {
      style.caption("MONITOR OFF", 11, style.TOKENS.dim, "off"),
    }))
    return
  end
  local gauges = { gauge("cpu", "CPU", s.cpu.usagePercent), gauge("mem", "MEMORY", s.ram.usagePercent) }
  if wantGpu then
    table.insert(gauges, gauge("gpu", "GPU", s.gpu and s.gpu.usagePercent))
  end
  local temp = s.cpu.tempC and string.format("%d°", math.floor(s.cpu.tempC + 0.5)) or "--"
  local foot = ui.row({ key = "foot", gap = 14, align = "center", justify = "center" }, {
    ui.row({ key = "t", gap = 3, align = "center" }, {
      ui.glyph({ key = "g", name = "temperature", size = 12, color = style.TOKENS.accent }),
      style.dotText(temp, 12, style.TOKENS.fg, "v"),
    }),
    ui.row({ key = "rx", gap = 3, align = "center" }, {
      ui.glyph({ key = "g", name = "arrow-down", size = 12, color = style.TOKENS.accent }),
      style.dotText(units.rate(s.net.rxBytesPerSec), 12, style.TOKENS.fg, "v"),
    }),
    ui.row({ key = "tx", gap = 3, align = "center" }, {
      ui.glyph({ key = "g", name = "arrow-up", size = 12, color = style.TOKENS.accent }),
      style.dotText(units.rate(s.net.txBytesPerSec), 12, style.TOKENS.fg, "v"),
    }),
  })
  desktopWidget.render(style.card({ key = "card", align = "center", gap = 12 }, {
    ui.row({ key = "gauges", gap = 16, justify = "center" }, gauges), foot,
  }))
end

function update() draw() end

noctalia.setUpdateInterval(2000)
update()
