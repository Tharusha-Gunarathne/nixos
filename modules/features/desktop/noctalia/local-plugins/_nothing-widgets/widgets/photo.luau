--!nonstrict
-- Photo (upstream "photo"): one picture in a rounded frame.
local style = require("./lib/style.luau")

local SIZE = 200

function update()
  local path = noctalia.getConfig("image_path") or ""
  if path == "" or not noctalia.fileExists(path) then
    -- Same 200 x 200 frame as the photo itself, so picking one does not resize.
    desktopWidget.render(ui.column({ key = "card", width = SIZE, height = SIZE, radius = style.TOKENS.radius,
      fill = style.TOKENS.cardFill, border = style.TOKENS.cardBorder, borderWidth = 1,
      align = "center", justify = "center", gap = 6 }, {
      ui.glyph({ key = "g", name = "photo", size = 28, color = style.TOKENS.dim }),
      style.caption("PICK A PHOTO", 10, style.TOKENS.dim, "hint"),
    }))
    return
  end
  desktopWidget.render(ui.image({ key = "photo", path = path, width = SIZE, height = SIZE, radius = style.TOKENS.radius,
    fit = "cover", border = style.TOKENS.cardBorder, borderWidth = 1 }))
end

noctalia.setUpdateInterval(60000)
update()
