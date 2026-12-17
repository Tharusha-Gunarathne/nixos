--!nonstrict
-- Calendar: this month as a dot-font grid. Month name in serif, weekday
-- letters as tracked captions, weekends dimmed, today on an accent dot.
local style = require("./lib/style.luau")
local cal = require("./lib/calendar.luau")

local CELL = 26

local function dayCell(key, day, isToday, weekend)
  if day == 0 then
    return ui.box({ key = key, width = CELL, height = CELL })
  end
  return ui.column({ key = key, width = CELL, height = CELL, radius = CELL / 2,
    fill = isToday and style.TOKENS.accent or nil, align = "center", justify = "center" }, {
    style.dotText(tostring(day), 12, isToday and "surface" or (weekend and style.TOKENS.dim or style.TOKENS.fg), "n"),
  })
end

function update()
  local now = os.time()
  local year = tonumber(noctalia.formatTime("%Y", now)) or 1970
  local month = tonumber(noctalia.formatTime("%m", now)) or 1
  local today = tonumber(noctalia.formatTime("%d", now)) or 1
  local weekStart = noctalia.getConfig("week_start") or "monday"
  local f = style.fonts()

  local head = {}
  for i, letter in cal.weekdayLetters(weekStart) do
    table.insert(head, ui.column({ key = "h" .. i, width = CELL, align = "center" }, {
      style.caption(letter, 9, cal.isWeekend(i, weekStart) and style.TOKENS.dim or style.TOKENS.fg, "l"),
    }))
  end

  -- Always six week rows (a month spans 4-6), so the card does not change
  -- height from one month to the next.
  local weeks = cal.grid(year, month, weekStart)
  while #weeks < 6 do table.insert(weeks, { 0, 0, 0, 0, 0, 0, 0 }) end
  local rows = {}
  for r, week in weeks do
    local cells = {}
    for c, day in week do
      table.insert(cells, dayCell("c" .. c, day, day == today, cal.isWeekend(c, weekStart)))
    end
    table.insert(rows, ui.row({ key = "w" .. r, gap = 4 }, cells))
  end

  desktopWidget.render(style.card({ key = "card", gap = 10, padding = 14 }, {
    ui.row({ key = "top", justify = "space_between", align = "center" }, {
      ui.label({ key = "month", text = noctalia.formatTime("%B", now), fontSize = 22,
        fontFamily = f.serif, color = style.TOKENS.accent }),
      style.caption(tostring(year), 10, style.TOKENS.dim, "year"),
    }),
    ui.row({ key = "head", gap = 4 }, head),
    ui.column({ key = "grid", gap = 4 }, rows),
  }))
end

noctalia.setUpdateInterval(60000)
update()
