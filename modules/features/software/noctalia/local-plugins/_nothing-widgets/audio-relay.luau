--!nonstrict
-- Hidden bar entry. Noctalia delivers the audio spectrum only to bar
-- widgets, so this relays it into noctalia.state["spectrum"] for the Glyph
-- and Visualizer desktop widgets: at most 20 times a second while audio
-- plays, once when it stops, nothing while idle.
local relay = require("./lib/relay.luau")

local r = relay.new()

function onAudioSpectrum(valuesCsv, stateCsv)
  local s = relay.parse(valuesCsv, stateCsv)
  if relay.shouldPublish(r, noctalia.nowMs(), s.active) then
    noctalia.state.set("spectrum", s.active and s or { active = false, values = {} })
  end
end

function update()
  barWidget.render(ui.row({ key = "relay", width = 0, height = 0 }, {}))
end

update()
