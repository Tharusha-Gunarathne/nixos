--!nonstrict
-- Greeting (upstream "greeting"): GOOD AFTERNOON in dot type over the time.
local style = require("./lib/style.luau")
local tf = require("./lib/timefmt.luau")

function update()
  local now = os.time()
  local h = tonumber(noctalia.formatTime("%H", now)) or 0
  local m = tonumber(noctalia.formatTime("%M", now)) or 0
  local greeting = tf.greeting(h)
  local first, second = string.match(greeting, "^(%S+)%s+(.+)$")
  local hm = tf.hm(h, m, noctalia.getConfig("use_24h") ~= false)
  desktopWidget.render(style.card({ key = "card", align = "center", justify = "center", gap = 6, minWidth = 190 }, {
    style.dotText(first, 24, style.TOKENS.fg, "l1"),
    style.dotText(second, 24, style.TOKENS.fg, "l2"),
    ui.row({ key = "time", gap = 6, align = "center" }, {
      style.dotText(string.sub(hm, 1, 2), 34, style.TOKENS.fg, "h"),
      style.dotText(":", 34, style.TOKENS.accent, "c"),
      style.dotText(string.sub(hm, 4, 5), 34, style.TOKENS.fg, "m"),
    }),
  }))
end

noctalia.setUpdateInterval(1000)
update()
