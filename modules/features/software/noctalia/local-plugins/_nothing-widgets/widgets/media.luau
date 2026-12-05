--!nonstrict
-- Media (upstream "media"): album art or a dot-matrix note, title and
-- artist, and previous / play-pause / next through Noctalia's media IPC.
local style = require("./lib/style.luau")

local NOTE = {
  { 0, 0, 0, 1, 1, 1, 1 }, { 0, 0, 0, 1, 0, 0, 1 }, { 0, 0, 0, 1, 0, 0, 1 },
  { 0, 0, 0, 1, 0, 0, 1 }, { 0, 1, 1, 1, 0, 1, 1 }, { 1, 1, 1, 1, 1, 1, 1 }, { 0, 1, 1, 0, 1, 1, 0 },
}

local function media(action)
  return function() noctalia.runAsync({ "noctalia", "msg", "media", action }) end
end

local function localArt(url: string): string?
  if string.sub(url, 1, 7) == "file://" then
    local path = string.gsub(string.sub(url, 8), "%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end)
    if noctalia.fileExists(path) then return path end
  end
  return nil
end

function update()
  local p = noctalia.mediaPlayer()
  local f = style.fonts()
  local art
  local artPath = p and localArt(p.artUrl or "")
  if artPath then
    art = ui.image({ key = "art", path = artPath, width = 92, height = 92, radius = 16, fit = "cover" })
  else
    art = ui.column({ key = "art", width = 92, height = 92, align = "center", justify = "center" }, {
      style.dotGrid(NOTE, 8, 3, function(v)
        if v == 0 then return nil end
        return p and style.TOKENS.accent or style.TOKENS.fg, p and 1 or 0.5
      end, "note"),
    })
  end
  local playing = p and p.status == "Playing"
  local controls = ui.row({ key = "ctl", gap = 6, justify = "center", visible = p ~= nil }, {
    ui.button({ key = "prev", glyph = "player-skip-back", variant = "ghost", onClick = media("previous") }),
    ui.button({ key = "play", glyph = playing and "player-pause" or "player-play", variant = "primary",
      onClick = media("toggle") }),
    ui.button({ key = "next", glyph = "player-skip-forward", variant = "ghost", onClick = media("next") }),
  })
  local artists = p and table.concat(p.artists or {}, ", ") or ""
  desktopWidget.render(style.card({ key = "card", align = "center", gap = 8, minWidth = 190 }, {
    art,
    ui.label({ key = "title", text = p and p.title or "NOTHING PLAYING", fontSize = 13, fontWeight = "semibold",
      fontFamily = f.sans, color = style.TOKENS.fg, maxLines = 1, maxWidth = 170, textAlign = "center" }),
    ui.label({ key = "artist", text = artists, fontSize = 11, fontFamily = f.sans, color = style.TOKENS.dim,
      maxLines = 1, maxWidth = 170, textAlign = "center", visible = artists ~= "" }),
    controls,
  }))
end

noctalia.setUpdateInterval(1000)
update()
