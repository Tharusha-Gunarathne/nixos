--!nonstrict
-- Visualizer (upstream "visualizer"): radial bars that follow the music.
-- Bars come from a pre-rendered set (one transparent PNG per bar and
-- level, made once per accent colour), stacked and swapped natively, so
-- animating costs no extra processes.
local style = require("./lib/style.luau")
local relay = require("./lib/relay.luau")

local PYTHON = "@python@"
local SIZE, BARS, LEVELS = 180, 24, 8

local spectrum = { active = false, values = {} }
local prefix = nil      -- path prefix of a complete atlas
local building = nil    -- prefix being rendered

local function atlas()
  local dir = noctalia.pluginDataDir()
  if not dir then return nil end
  local accent = noctalia.getColor(style.TOKENS.accent) or "#ffffff"
  local want = dir .. "/viz-" .. string.gsub(accent, "#", "") .. "-" .. SIZE
  if prefix == want then return prefix end
  if noctalia.fileExists(want .. "-" .. (BARS - 1) .. "-" .. (LEVELS - 1) .. ".png") then
    prefix = want
    return prefix
  end
  if building ~= want then
    building = want
    noctalia.runAsync({ PYTHON, "-I", noctalia.pluginDir() .. "/render.py", "--request",
      noctalia.json.encode({ kind = "radial_set", size = SIZE, bars = BARS, levels = LEVELS, scale = 2,
        colours = { on = accent } }), "--output", want }, function(res)
      if building == want then building = nil end
      if res.exitCode == 0 then
        prefix = want
        -- Drop bar sets made for earlier accent colours or sizes.
        local keep = string.match(want, "[^/]+$")
        for _, f in noctalia.listDir(dir) or {} do
          if string.sub(f, 1, 4) == "viz-" and string.sub(f, 1, #keep + 1) ~= keep .. "-" then
            noctalia.removeFile(dir .. "/" .. f)
          end
        end
        update()
      else noctalia.log("visualizer atlas failed: " .. (res.stderr or "")) end
    end, 60000)
  end
  return prefix
end

function update()
  local p = atlas()
  local layers = {}
  if p then
    local levels = relay.bands(spectrum.active and spectrum.values or {}, BARS)
    for i = 1, BARS do
      local lvl = math.clamp(math.floor(levels[i] * (LEVELS - 1) + 0.5), 0, LEVELS - 1)
      table.insert(layers, ui.image({ key = "b" .. i, path = p .. "-" .. (i - 1) .. "-" .. lvl .. ".png",
        width = SIZE, height = SIZE, opacity = spectrum.active and 1 or 0.45 }))
    end
  else
    table.insert(layers, ui.box({ key = "wait", width = SIZE, height = SIZE }))
  end
  desktopWidget.render(style.card({ key = "card", align = "center", justify = "center" }, {
    ui.column({ key = "stack", gap = -SIZE, align = "center" }, layers),
  }))
end

noctalia.state.watch("spectrum", function(v)
  spectrum = v or { active = false, values = {} }
  update()
end)
noctalia.setUpdateInterval(60000)
update()
