--!nonstrict
-- Pet (upstream "pet"): a dot-matrix cat, dog, hamster or robot peeking
-- over the edge. Frames are split from the upstream sprite sheets at build
-- time and swapped natively at the sheet's 10 fps.
local style = require("./lib/style.luau")

local meta = nil
local frame = 0
-- Pause between loops (rest_seconds setting): idle ticks once a second.
local function restSeconds()
  local r = tonumber(noctalia.getConfig("rest_seconds"))
  return r and math.clamp(r, 0, 120) or 3
end
local restUntil = 0

local function loadMeta()
  if meta then return meta end
  local text = noctalia.readFile(noctalia.pluginDir() .. "/pets/pets.json")
  local ok, data = pcall(noctalia.json.decode, text or "")
  meta = ok and type(data) == "table" and data or {}
  return meta
end

function update()
  local m = loadMeta()
  local pet = noctalia.getConfig("animal") or "cat"
  local info = m[pet] or m.cat
  if not info then
    desktopWidget.render(style.caption("NO PET", 11, style.TOKENS.dim, "none"))
    return
  end
  if os.time() < restUntil then
    noctalia.setUpdateInterval(1000)
  else
    frame = (frame + 1) % info.frames
    local rest = restSeconds()
    if frame == 0 and rest > 0 then restUntil = os.time() + rest end
    noctalia.setUpdateInterval((frame == 0 and rest > 0) and 1000 or info.ms)
  end
  local img = ui.image({ key = "pet", path = noctalia.pluginDir() .. "/pets/" .. pet .. "/" .. frame .. ".png",
    width = info.width, height = info.height, fit = "contain" })
  if noctalia.getConfig("card") then
    desktopWidget.render(style.card({ key = "card", align = "center", justify = "end", padding = 8 }, { img }))
  else
    desktopWidget.render(img)
  end
end

noctalia.setUpdateInterval(100)
update()
