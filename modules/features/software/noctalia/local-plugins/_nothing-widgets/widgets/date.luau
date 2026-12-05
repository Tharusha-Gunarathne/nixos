--!nonstrict
-- Date page (upstream "date"): short weekday in accent serif top-right,
-- big serif day number, folded corner bottom-right.
local style = require("./lib/style.luau")

function update()
  local now = os.time()
  local f = style.fonts()
  desktopWidget.render(style.card({ key = "card", gap = 0, padding = 14, minWidth = 168, minHeight = 168 }, {
    ui.row({ key = "top", justify = "end" }, {
      ui.label({ key = "wd", text = noctalia.formatTime("%a", now), fontSize = 22,
        fontFamily = f.serif, color = style.TOKENS.accent }),
    }),
    ui.row({ key = "mid", justify = "center", flexGrow = 1 }, {
      ui.label({ key = "day", text = tostring(tonumber(noctalia.formatTime("%d", now))),
        fontSize = 120, fontFamily = f.serif, color = style.TOKENS.fg, baseline = "inkCentered" }),
    }),
    ui.row({ key = "bottom", justify = "end" }, {
      ui.box({ key = "fold", width = 22, height = 22, radius = 6, fill = style.TOKENS.dim, opacity = 0.35 }),
    }),
  }))
end

noctalia.setUpdateInterval(60000)
update()
