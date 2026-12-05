--!nonstrict
-- Note (upstream "note"): accent NOTE heading and free text.
local style = require("./lib/style.luau")

function update()
  local text = noctalia.getConfig("text") or ""
  desktopWidget.render(style.card({ key = "card", gap = 10, minWidth = 200, minHeight = 180 }, {
    style.dotText("NOTE", 16, style.TOKENS.accent, "title"),
    ui.label({ key = "body", text = text ~= "" and text or "Write a note in the widget settings.",
      fontSize = 13, fontFamily = style.fonts().sans, maxWidth = 180, maxLines = 12,
      color = text ~= "" and style.TOKENS.fg or style.TOKENS.dim }),
  }))
end

noctalia.setUpdateInterval(60000)
update()
