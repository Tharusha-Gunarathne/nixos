--!nonstrict
-- Focus timer (upstream "pomodoro"): ring of the current phase, mm:ss,
-- FOCUS / BREAK caption, round dots, and reset / play-pause / skip.
local style = require("./lib/style.luau")
local render = require("./lib/render.luau")
local pomo = require("./lib/pomodoro.luau")

local SIZE = 150

local function cfg()
  return { focus = math.max(1, noctalia.getConfig("focus_minutes") or 25),
    rest = math.max(1, noctalia.getConfig("break_minutes") or 5) }
end

local s = noctalia.state.get("pomodoro") or pomo.new(cfg())
local draw -- full redraw; update() below gates it while the timer is idle

-- Another placement of this widget shares the timer: follow its changes.
noctalia.state.watch("pomodoro", function(v)
  if type(v) == "table" and v ~= s then
    s = v
    draw()
  end
end)

local function set(n)
  s = n
  noctalia.state.set("pomodoro", s)
  draw()
end

draw = function()
  local now = os.time()
  local c = cfg()
  if not s.running and s.elapsed == 0 then
    s.focus, s.rest = c.focus, c.rest
  end
  local n = pomo.tick(s, now)
  if n ~= s then
    local notify = (noctalia.state.get("pomodoro") or {}).startedAt ~= n.startedAt
    s = n
    noctalia.state.set("pomodoro", s)
    if notify then noctalia.notify(s.phase == "rest" and "Focus done" or "Break over",
      s.phase == "rest" and "Take a break." or "Back to focus.") end
  end
  desktopWidget.setWantsSecondTicks(s.running)
  local left = pomo.remaining(s, now)
  local mmss = string.format("%02d:%02d", math.floor(left / 60), left % 60)
  local dots = {}
  for i = 1, 4 do
    table.insert(dots, ui.box({ key = "r" .. i, width = 4, height = 4, radius = 2,
      fill = i <= (s.rounds % 4) and style.TOKENS.accent or style.TOKENS.fg, opacity = i <= (s.rounds % 4) and 1 or 0.25 }))
  end
  desktopWidget.render(style.card({ key = "card", align = "center", gap = 10 }, {
    ui.column({ key = "stack", gap = -SIZE, align = "center" }, {
      render.image({ key = "ring", kind = "ring", size = SIZE, dots = 60, value = 1 - pomo.fraction(s, now),
        colours = { on = s.phase == "focus" and style.TOKENS.accent or style.TOKENS.fg, off = "outline_variant" } },
        function() draw() end),
      ui.column({ key = "c", width = SIZE, height = SIZE, align = "center", justify = "center", gap = 6 }, {
        style.dotText(mmss, 28, style.TOKENS.fg, "t"),
        style.caption(s.phase == "focus" and "FOCUS" or "BREAK", 10, style.TOKENS.dim, "p"),
        ui.row({ key = "rounds", gap = 4 }, dots),
      }),
    }),
    ui.row({ key = "ctl", gap = 10, align = "center" }, {
      ui.button({ key = "reset", glyph = "refresh", variant = "ghost", onClick = function() set(pomo.reset(s, os.time())) end }),
      style.accentButton("play", s.running and "player-pause" or "player-play",
        function() set(pomo.toggle(s, os.time())) end),
      ui.button({ key = "skip", glyph = "player-track-next", variant = "ghost", onClick = function() set(pomo.skip(s, os.time())) end }),
    }),
  }))
end

-- Running: second ticks redraw the countdown. Idle: only the palette tick,
-- redrawing within ~2 s of a theme change.
function update()
  if s.running or render.paletteChanged() then draw() end
end

noctalia.setUpdateInterval(render.PALETTE_TICK_MS)
draw()
