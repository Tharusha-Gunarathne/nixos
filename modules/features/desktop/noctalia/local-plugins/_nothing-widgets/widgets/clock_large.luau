--!nonstrict
-- Large clock (upstream "clock-digital-large"): hours over minutes in big
-- spaced dot digits on a card.
local style = require("./lib/style.luau")
local tf = require("./lib/timefmt.luau")

function update()
  local use24 = noctalia.getConfig("use_24h") ~= false
  local now = os.time()
  local hm = tf.hm(tonumber(noctalia.formatTime("%H", now)) or 0,
    tonumber(noctalia.formatTime("%M", now)) or 0, use24)
  local function line(key, text, color)
    return style.dotText(style.track(text, 1), 54, color, key)
  end
  desktopWidget.render(style.card({ key = "card", align = "center", justify = "center", gap = 4 }, {
    line("h", string.sub(hm, 1, 2), style.TOKENS.fg),
    line("m", string.sub(hm, 4, 5), style.TOKENS.accent),
  }))
end

noctalia.setUpdateInterval(1000)
update()
