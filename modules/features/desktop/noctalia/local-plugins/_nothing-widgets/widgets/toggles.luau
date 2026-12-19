--!nonstrict
-- Quick toggles (upstream "toggles"): Wi-Fi, Bluetooth, airplane mode and
-- sound as round buttons, plus a dotted volume bar. State is polled every
-- few seconds with nmcli / bluetoothctl / rfkill / wpctl; a missing tool
-- disables its button.
local style = require("./lib/style.luau")

local st = { wifi = nil, bt = nil, airplane = nil, muted = nil, volume = nil }
local busy = 0
local draw

local function run(argv, cb)
  busy += 1
  local ok = noctalia.runAsync(argv, function(r)
    busy -= 1
    cb(r.exitCode == 0 and r.stdout or nil)
    if busy == 0 then draw() end
  end, 3000)
  if not ok then busy -= 1; cb(nil) end
end

local function poll()
  if busy > 0 then return end
  run({ "nmcli", "radio", "wifi" }, function(out) st.wifi = out and string.match(out, "enabled") ~= nil end)
  run({ "bluetoothctl", "show" }, function(out)
    st.bt = out and string.match(out, "Powered:%s*yes") ~= nil end)
  run({ "rfkill", "-n", "-o", "SOFT" }, function(out)
    if not out then st.airplane = nil return end
    local any, all = false, true
    for line in string.gmatch(out, "%S+") do any = true; all = all and line == "blocked" end
    st.airplane = any and all
  end)
  run({ "wpctl", "get-volume", "@DEFAULT_AUDIO_SINK@" }, function(out)
    if not out then st.muted, st.volume = nil, nil return end
    st.volume = tonumber(string.match(out, "Volume:%s*([%d%.]+)"))
    st.muted = string.find(out, "MUTED", 1, true) ~= nil
  end)
end

local function act(argv)
  return function() noctalia.runAsync(argv, function() poll() end, 3000) end
end

local function toggle(key, glyph, label, on, onClick)
  local known = on ~= nil
  return ui.column({ key = key, align = "center", gap = 5 }, {
    ui.column({ key = "btn", width = 44, height = 44, radius = 22,
      fill = on and style.TOKENS.accent or style.TOKENS.cardFill,
      border = on and style.TOKENS.accent or style.TOKENS.cardBorder, borderWidth = 1,
      align = "center", justify = "center", opacity = known and 1 or 0.4, onClick = known and onClick or nil }, {
      -- "surface" on the accent, as style.accentButton does.
      ui.glyph({ key = "g", name = glyph, size = 18, color = on and "surface" or style.TOKENS.fg }),
    }),
    style.caption(label, 9, style.TOKENS.dim, "l"),
  })
end

draw = function()
  local vol = st.volume or 0
  desktopWidget.render(style.card({ key = "card", gap = 12, minWidth = 250 }, {
    ui.row({ key = "row", gap = 10, justify = "space_between" }, {
      toggle("wifi", st.wifi == false and "wifi-off" or "wifi", "Wi-Fi", st.wifi,
        act({ "nmcli", "radio", "wifi", st.wifi and "off" or "on" })),
      toggle("bt", st.bt == false and "bluetooth-off" or "bluetooth", "Bluetooth", st.bt,
        act({ "bluetoothctl", "power", st.bt and "off" or "on" })),
      toggle("air", "plane", "Airplane", st.airplane,
        act({ "rfkill", st.airplane and "unblock" or "block", "all" })),
      toggle("snd", st.muted and "volume-3" or "volume", "Sound", st.muted ~= nil and not st.muted,
        act({ "wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "toggle" })),
    }),
    ui.row({ key = "vh", justify = "space_between", align = "center" }, {
      style.caption("VOLUME", 9, style.TOKENS.dim, "vl"),
      style.dotText(st.volume and (math.floor(vol * 100 + 0.5) .. "%") or "--", 11, style.TOKENS.fg, "vv"),
    }),
    style.dotBar(st.muted and 0 or math.min(1, vol), 30, 4, style.TOKENS.accent, "vol"),
  }))
end

function update()
  poll()
  draw()
end

-- State changes come from clicks here (re-polled at once) or elsewhere;
-- 20 s keeps the background cost to four short commands per 20 s.
noctalia.setUpdateInterval(20000)
update()
