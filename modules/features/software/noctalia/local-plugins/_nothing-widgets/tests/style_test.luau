local T = require("./t.luau")
local style = require("../lib/style.luau")
-- scale_clamps
T.eq(style.scale(10, 10, 200, 200), 0.4, "tiny box clamps to 0.4")
T.eq(style.scale(2000, 2000, 200, 200), 3, "huge box clamps to 3")
T.eq(style.scale(200, 200, 200, 200), 1, "design size is 1")
T.eq(style.scale(400, 100, 200, 200), 0.5, "limited by the tighter axis")
-- per-widget settings: accent_color and corner_radius come from the
-- instance config, with the Nothing defaults when unset.
T.eq(style.TOKENS.accent, "primary", "no shell: default accent")
T.eq(style.TOKENS.radius, 24, "no shell: default radius")
local cfg = {}
style.setHost({ getConfig = function(k) return cfg[k] end, getColor = function(r) return r == "tertiary" and "#123456" or nil end })
T.eq(style.TOKENS.accent, "primary", "unset accent is primary")
cfg.accent_color = "tertiary"
T.eq(style.TOKENS.accent, "tertiary", "role accent")
cfg.accent_color = "#ff8800"
T.eq(style.TOKENS.accent, "#ff8800", "hex accent")
cfg.accent_color = ""
T.eq(style.TOKENS.accent, "primary", "empty accent falls back")
cfg.corner_radius = 8
T.eq(style.TOKENS.radius, 8, "custom radius")
cfg.corner_radius = -5
T.eq(style.TOKENS.radius, 0, "radius clamps at 0")
T.eq(style.TOKENS.fg, "on_surface", "other tokens unchanged")
-- hex(): role -> palette hex, hex passes through, unknown -> fallback
T.eq(style.hex("tertiary"), "#123456", "role resolved")
T.eq(style.hex("#abcdef"), "#abcdef", "hex passthrough")
T.eq(style.hex("nope"), "#ffffff", "unknown role fallback")
-- card colour + opacity: the inner card follows card_color / card_opacity
cfg = {}
T.eq(style.TOKENS.cardFill, "surface_container", "default card fill")
T.eq(style.TOKENS.cardBorder, "outline_variant", "default card border")
cfg.card_color = "secondary"
T.eq(style.TOKENS.cardFill, "secondary", "role card colour")
T.eq(style.TOKENS.cardColor, "secondary", "base card colour")
cfg.card_opacity = 50
T.eq(style.TOKENS.cardFill, "secondary/0.50", "role at 50%")
T.eq(style.TOKENS.cardBorder, "outline_variant/0.50", "border fades with card")
cfg.card_color = "#ff8800"
T.eq(style.TOKENS.cardFill, "#ff880080", "hex gains alpha byte")
T.eq(style.TOKENS.cardColor, "#ff8800", "base colour has no alpha")
cfg.card_opacity = 0
T.eq(style.TOKENS.cardFill, "#ff880000", "fully transparent")
cfg.card_opacity = 250
T.eq(style.TOKENS.cardFill, "#ff8800", "opacity clamps at 100")
cfg.card_color = ""
T.eq(style.TOKENS.cardFill, "surface_container", "empty colour falls back")
-- withAlpha
T.eq(style.withAlpha("primary", 1), "primary", "opaque role unchanged")
T.eq(style.withAlpha("primary/0.5", 0.5), "primary/0.25", "role alpha multiplies")
T.eq(style.withAlpha("#11223380", 0.5), "#11223340", "hex alpha multiplies")
style.setHost(nil)
T.done("style_test")
