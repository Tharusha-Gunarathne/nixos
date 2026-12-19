--!nonstrict
-- Uptime (upstream "uptime"): current uptime and a bar per day of the last
-- week (longest uptime seen that day), today in the accent colour.
local style = require("./lib/style.luau")
local up = require("./lib/uptime.luau")

local BAR_H = 40
local log = nil

local function logPath()
  local dir = noctalia.pluginDataDir()
  return dir and (dir .. "/uptime.json") or nil
end

function update()
  local raw = noctalia.readFile("/proc/uptime") or "0"
  local seconds = tonumber(string.match(raw, "^(%S+)")) or 0
  local path = logPath()
  if log == nil then
    log = {}
    local text = path and noctalia.readFile(path)
    if text then
      local ok, data = pcall(noctalia.json.decode, text)
      if ok and type(data) == "table" then log = data end
    end
  end
  local now = os.time()
  local today = noctalia.formatTime("%Y-%m-%d", now)
  log = up.record(log, today, seconds)
  if path then noctalia.writeFile(path, noctalia.json.encode(log)) end

  local bars = {}
  for i = 6, 0, -1 do
    local t = now - i * 86400
    local date = noctalia.formatTime("%Y-%m-%d", t)
    local v = log[date] or 0
    local isToday = i == 0
    table.insert(bars, ui.column({ key = "d" .. i, align = "center", gap = 4, flexGrow = 1 }, {
      ui.column({ key = "track", height = BAR_H, justify = "end", align = "center" }, {
        ui.box({ key = "bar", width = 8, height = math.max(3, math.min(1, v / 86400) * BAR_H), radius = 2,
          fill = isToday and style.TOKENS.accent or style.TOKENS.fg, opacity = isToday and 1 or (v > 0 and 0.45 or 0.12) }),
      }),
      style.caption(string.upper(noctalia.formatTime("%a", t)), 8, isToday and style.TOKENS.accent or style.TOKENS.dim, "l"),
    }))
  end
  desktopWidget.render(style.card({ key = "card", gap = 10, minWidth = 240 }, {
    ui.row({ key = "head", justify = "space_between", align = "center" }, {
      style.caption("UPTIME", 10, style.TOKENS.dim, "t"),
      style.dotText(up.hm(seconds), 13, style.TOKENS.fg, "v"),
    }),
    ui.row({ key = "bars", gap = 4 }, bars),
  }))
end

noctalia.setUpdateInterval(60000)
update()
