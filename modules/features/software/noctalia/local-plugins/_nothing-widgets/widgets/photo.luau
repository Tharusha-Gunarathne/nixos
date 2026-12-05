--!nonstrict
-- Photo (upstream "photo"): one picture in a rounded frame.
local style = require("./lib/style.luau")

function update()
  local path = noctalia.getConfig("image_path") or ""
  if path == "" or not noctalia.fileExists(path) then
    desktopWidget.render(style.card({ key = "card", align = "center", justify = "center", minWidth = 160, minHeight = 160 }, {
      ui.glyph({ key = "g", name = "photo", size = 28, color = style.TOKENS.dim }),
      style.caption("PICK A PHOTO", 10, style.TOKENS.dim, "hint"),
    }))
    return
  end
  desktopWidget.render(ui.image({ key = "photo", path = path, width = 200, height = 200, radius = style.TOKENS.radius,
    fit = "cover", border = style.TOKENS.cardBorder, borderWidth = 1 }))
end

noctalia.setUpdateInterval(60000)
update()
