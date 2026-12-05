--!nonstrict
-- Digital and World clock (upstream "clock-digital"): date line over
-- dot-matrix HH:MM with an accent colon. A timezone setting turns it into a
-- world clock with the city as caption.
local style = require("./lib/style.luau")
local tf = require("./lib/timefmt.luau")

function update()
  local tz = noctalia.getConfig("timezone") or ""
  if tz ~= "" and not noctalia.isValidTimezone(tz) then tz = "" end
  local use24 = noctalia.getConfig("use_24h") ~= false
  local now = os.time()
  local h = tonumber(noctalia.formatTime("%H", now, tz)) or 0
  local m = tonumber(noctalia.formatTime("%M", now, tz)) or 0
  local hm = tf.hm(h, m, use24)
  local top = tf.city(tz) or noctalia.formatTime("%a, %-d %b", now, tz)
  local time = ui.row({ key = "time", gap = 2, align = "center" }, {
    style.dotText(string.sub(hm, 1, 2), 64, style.TOKENS.fg, "h"),
    style.dotText(":", 64, style.TOKENS.accent, "colon"),
    style.dotText(string.sub(hm, 4, 5), 64, style.TOKENS.fg, "m"),
    ui.label({ key = "ap", text = use24 and "" or tf.ampm(h), fontSize = 14,
      fontFamily = style.fonts().sans, color = style.TOKENS.dim, visible = not use24 }),
  })
  desktopWidget.render(ui.column({ key = "clock", align = "center", gap = 4 }, {
    ui.label({ key = "date", text = top, fontSize = 16, fontWeight = "semibold",
      fontFamily = style.fonts().sans, color = style.TOKENS.fg }),
    time,
  }))
end

noctalia.setUpdateInterval(1000)
update()
