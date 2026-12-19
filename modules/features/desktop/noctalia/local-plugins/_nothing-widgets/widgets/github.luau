--!nonstrict
-- GitHub contributions: the token owner's calendar (private contributions
-- included) as a Nothing dot grid in the accent colour. The token is read
-- from .env.local at fetch time and never stored, logged or shown; the
-- username is never requested.
local style = require("./lib/style.luau")
local envtoken = require("./lib/envtoken.luau")
local github = require("./lib/github.luau")

local ENV_FILE = "@envfile@"
local DOT, GAP = 7, 3
local ALPHA = { [1] = 0.35, [2] = 0.55, [3] = 0.8, [4] = 1 }

local state = { interval = 1800, failures = 0, error = nil }
local nextAt = 0
local inFlight = false
local grid = nil   -- { weeks, total, max }
local calendar = nil -- raw API response, kept for the yearly total
local fetchedAt = 0

local function cachePath()
  local dir = noctalia.pluginDataDir()
  return dir and (dir .. "/github.json") or nil
end

local function loadCache()
  local path = cachePath()
  if not path then return end
  local text = noctalia.readFile(path)
  if not text then return end
  local ok, data = pcall(noctalia.json.decode, text)
  if ok and type(data) == "table" and data.calendar then
    local okGrid, g = pcall(github.toGrid, data.calendar, 53)
    if okGrid then
      grid = g
      calendar = data.calendar
      fetchedAt = data.fetchedAt or 0
    end
  end
end

local function draw()
  local weeks = math.clamp(noctalia.getConfig("weeks") or 53, 8, 53)
  local year = tonumber(noctalia.formatTime("%Y", os.time())) or 1970
  local total = nil
  if calendar then
    local ok, n = pcall(github.yearTotal, calendar, year)
    if ok then total = n end
  end
  local header = ui.row({ key = "head", align = "center", justify = "space_between" }, {
    ui.row({ key = "title", gap = 6, align = "center" }, {
      ui.glyph({ key = "logo", name = "brand-github", size = 14, color = style.TOKENS.dim }),
      style.caption("CONTRIBUTIONS " .. tostring(year), 11, style.TOKENS.dim, "caption"),
      ui.box({ key = "stale", width = 5, height = 5, radius = 3, fill = style.TOKENS.dim,
        visible = grid ~= nil and (os.time() - fetchedAt) > 2 * state.interval }),
    }),
    style.dotText(total and tostring(total) or "--", 16, style.TOKENS.fg, "total"),
  })
  local body
  if grid then
    local cells = {}
    local first = math.max(1, #grid.weeks - weeks + 1)
    for day = 1, 7 do
      local row = {}
      for w = first, #grid.weeks do table.insert(row, grid.weeks[w][day]) end
      table.insert(cells, row)
    end
    body = style.dotGrid(cells, DOT, GAP, function(v)
      if v < 0 then return nil end
      local lvl = github.level(v, grid.max)
      if lvl == 0 then return style.TOKENS.fg, 0.1 end
      return style.TOKENS.accent, ALPHA[lvl]
    end, "grid")
  else
    -- Same footprint as the grid so loading / errors never resize the card.
    body = ui.column({ key = "empty", width = weeks * DOT + (weeks - 1) * GAP, height = 7 * DOT + 6 * GAP,
      justify = "center", align = "center" }, {
      style.caption(state.error or "LOADING", 11, style.TOKENS.dim, "msg"),
    })
  end
  -- The error line always takes its space (opacity, not visible) so a
  -- failed refresh over cached data does not grow the card.
  local showErr = state.error ~= nil and grid ~= nil
  local footer = ui.row({ key = "foot", justify = "space_between", opacity = showErr and 1 or 0 }, {
    style.caption(showErr and state.error or " ", 9, style.TOKENS.danger, "err"),
  })
  desktopWidget.render(style.card({ key = "card", gap = 10 }, { header, body, footer }))
end

local function fetch()
  if inFlight then return end
  local text = noctalia.readFile(ENV_FILE)
  local token = envtoken.parseToken(text)
  if not token then
    state.error = "NO TOKEN"
    nextAt = os.time() + state.interval
    draw()
    return
  end
  inFlight = true
  local started = noctalia.http({
    url = "https://api.github.com/graphql",
    method = "POST",
    headers = {
      "Authorization: bearer " .. token,
      "Content-Type: application/json",
      "User-Agent: noctalia-nothing-widgets",
    },
    body = noctalia.json.encode({ query = github.QUERY }),
  }, function(res)
    inFlight = false
    local good = false
    if res.ok and res.status == 200 then
      local ok, data = pcall(noctalia.json.decode, res.body)
      if ok and type(data) == "table" and data.data and data.data.viewer then
        local okGrid, g = pcall(github.toGrid, data, 53)
        if okGrid then
          good = true
          grid = g
          calendar = data
          fetchedAt = os.time()
          local path = cachePath()
          if path then
            -- Only the calendar is cached; no token, no login.
            noctalia.writeFile(path, noctalia.json.encode({ fetchedAt = fetchedAt, calendar = data }))
          end
        end
      end
    end
    nextAt = github.nextAttempt(state, os.time(), good, res.ok and res.status or 0)
    if not good and res.ok and res.status ~= 401 and res.status ~= 403 and res.status ~= 200 then
      noctalia.log("github contributions: HTTP " .. tostring(res.status))
    end
    draw()
  end)
  token = nil
  if not started then
    inFlight = false
    nextAt = github.nextAttempt(state, os.time(), false, 0)
  end
end

function update()
  state.interval = math.max(10, noctalia.getConfig("refresh_minutes") or 30) * 60
  if os.time() >= nextAt then fetch() end
  draw()
end

noctalia.setUpdateInterval(60 * 1000)
loadCache()
update()
