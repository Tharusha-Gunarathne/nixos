# Nothing-style desktop widgets for Noctalia — design

Date: 2026-12-05 · Branch: `umbriel` · Status: approved 2026-12-05

## Intent

Bring the look of **Nothing KDE Widgets** (opendesktop.org/p/2379816, source
`github.com/Contraill/Nothing-Kde-Theme`, `widgets/packages/*`, GPL-3.0) to the
Umbriel + Noctalia desktop, so the whole desktop reads as one design system
together with ClearClock (already installed, frosted font, `primary` accent).
Nothing's blue accent becomes the Noctalia `primary` role, so every widget
follows the wallpaper palette. Two additions the user asked for:

- **GitHub contributions**: dot-grid calendar, auto-refreshing, includes private
  contributions, never shows the username.
- **Devices**: batteries of this laptop, every connected Bluetooth device
  (earbuds, headphones, mouse, keyboard) and the KDE Connect phone (Galaxy
  S24 Ultra).

## Design language (from the Nothing source and screenshots)

- Dark rounded cards (`surface_container`-ish fill, ~24 px radius, thin
  `outline_variant` border at low opacity); circular/pill variants for small
  stats (weather temperature, hi/lo).
- Typography: **NothingDots** (dot-matrix) for numbers and headings,
  **Space Grotesk** for small labels, **Nothing Serif** for the big date number,
  all bundled in the upstream packages under OFL.
- Dotted progress rings and dotted bars; inactive dots in `on_surface` at low
  opacity, active dots in `primary`.
- Small uppercase captions with wide letter spacing (CPU, MEMORY, FOCUS, UPTIME).
- One accent colour only. Everything else monochrome.

## Goals

1. One local Noctalia plugin, `tharusha-gunarathne/nothing-widgets`, that ships
   each Nothing widget as its own `[[desktop_widget]]` entry, placeable and
   resizable in the desktop-widget editor.
2. All colours are Noctalia roles (`primary`, `on_surface`, `surface_container`,
   ...), never hex, so palette changes apply live.
3. Native Noctalia UI (`ui.column/row/box/label/graph/progress`) for anything
   rectangular: dot grids, dot-matrix text, dotted bars, cards.
4. Round elements (dotted rings, analog clock face, round Glyph Matrix) are
   drawn by a Python + Pillow helper into PNGs in `pluginDataDir`, shown with
   `ui.image`, re-rendered only when value, minute, size or palette changes
   (same pattern as ClearClock's `render.py`).
5. Declarative: installed through `local-plugins/`, enabled via
   `pluginsToEnable`, Pillow Python pinned from nixpkgs (no reliance on PATH).

## Non-goals

- Porting the Nothing global theme, panel, Kvantum, notification skin or sounds.
- KDE-style settings pages with preview cards; Noctalia's generated settings
  (one row per `[[desktop_widget.setting]]`) are used instead.
- Light mode variants as separate styles; light/dark follows Noctalia roles.

## Anti-goals (a failure even if it works)

- The GitHub token or username ending up in the Nix store, the repo,
  `settings.toml`, logs, or on screen.
- A helper that runs continuously or burns CPU when nothing changes; waking a
  sleeping dGPU (NVIDIA) just to read its stats.
- Journal spam (one warning per tick, like the earlier Modern Clock bug).
- Widgets that look like a different family from ClearClock.

## Constraints

- Noctalia v5.6.0, plugin API 59. Desktop widgets render a flex tree only; no
  canvas, no arcs, no absolute positioning.
- APIs available: `noctalia.http` (GitHub GraphQL, Open-Meteo),
  `noctalia.runAsync` (upower, busctl, kdeconnect), `noctalia.readFile`,
  `pluginDataDir`, `getColor`, system stats (cpu/ram/gpu/net/disk), MPRIS
  media player, audio spectrum callback, `setUpdateInterval`.
- `.env.local` (repo root, mode 600, git-ignored) holds `[github] access_token`.
  No GitHub username key exists, and none is needed: GraphQL `viewer` returns
  the token owner's own calendar, private contributions included.
- Device data: UPower (`upower -e`/`-i`) covers the laptop battery and
  Bluetooth HID/audio devices that report battery; BlueZ `Battery1` via
  `busctl` covers the rest; KDE Connect battery via the user-bus
  `org.kde.kdeconnect` daemon (`devices/<id>/battery`).
- Outputs: eDP-1 (1706x1066 logical), HDMI-A-3 when docked.

## Approaches considered

1. **Native only.** Lightest, instant recolour; rings become straight dotted
   bars, analog clock dropped. Rejected: loses the signature round elements.
2. **Native + image helper for round elements (chosen by the user).** Closest
   to Nothing at ClearClock-level cost.
3. **Everything rendered by one persistent helper.** Most faithful, allows
   smooth animation; heavy, constant CPU, harder to maintain. Rejected.

## Widget list

Order = build order. "Native" = pure flex tree; "Ring/Image" = helper PNG.

| # | Widget | Data | Rendering |
|---|--------|------|-----------|
| 1 | **Devices** (ports upstream `phone`, "Nothing KDE — Devices") — ring per device with %, device icon, name | UPower, BlueZ, KDE Connect | Ring/Image + native labels |
| 2 | **GitHub** — 53x7 dot grid, 5 accent intensities, total count | GitHub GraphQL `viewer.contributionsCollection` | Native |
| 3 | **System** — CPU and memory rings, temp, net down/up | noctalia system stats | Ring/Image + native |
| 4 | Digital and World clock (ports `clock-digital`; world mode = tz setting) | time | Native |
| 5 | Large clock (ports `clock-digital-large`, stacked dot digits) | time | Native |
| 6 | Analog clock (ports `clock-analog`) | time | Image (per minute) |
| 7 | — (World clock is a mode of #4, not a separate package) | | |
| 8 | Date page (weekday serif in accent, big serif day) | time | Native |
| 9 | Weather (pill + round temp + hi/lo) | Open-Meteo | Native |
| 10 | Media (dot-matrix note / art, controls) | MPRIS | Native |
| 11 | Uptime (week bar chart) | `/proc/uptime` + daily log in pluginDataDir | Native |
| 12 | Progress (year/day ring with %) | time | Ring/Image |
| 13 | Focus timer (ring, start/skip) | internal state | Ring/Image + native buttons |
| 14 | Greeting (GOOD AFTERNOON + time) | time | Native |
| 15 | Note | widget setting text | Native |
| 16 | Quick toggles (Wi-Fi, BT, airplane, sound, volume dots) | noctalia IPC / nmcli / wpctl | Native |
| 17 | Photo | image path setting | Native `ui.image` |
| 18 | Glyph Matrix (25x25 round dot matrix: clock / smiley) | time | Native dot grid, round mask |
| 19 | Visualizer (radial bars) | audio spectrum | Image (throttled) |
| 20 | Glyph (beat lights) | audio spectrum | Native |
| 21 | Pet (dot-matrix cat peeking) | static frames | Native image |

## Key behaviour

- **GitHub**: refresh every 30 min (setting); cached JSON in `pluginDataDir`
  so the grid shows instantly at login and offline. Token read at runtime from
  `<repoRoot>/.env.local` with `noctalia.readFile`; the repo path (not secret)
  is substituted in at build time. Missing/invalid token → card shows
  "NO TOKEN" / "AUTH ERROR", no retries faster than the refresh interval.
  Token needs `read:user` (and `repo` for private repo contributions to be
  counted — GitHub counts them for the viewer either way when "private
  contributions" is on in the profile).
- **Devices**: poll every 60 s; a device appears only while connected and
  reporting battery; charging shown with an accent bolt; ≤20 % ring turns
  `error`. Up to 4 per card, then a second row.
- **Helper** (`render.py`): one process per render request, pure function of a
  JSON request → PNG; filenames keyed by hash so unchanged requests are not
  re-rendered. Pillow Python pinned via `pkgs.python3.withPackages`.

## Layout on the desktop (initial, user rearranges in the editor)

ClearClock stays centred on eDP-1. Left column: Date page + Weather + System.
Right column: Devices + GitHub (wide) + Focus timer. Others installed but not
placed; the user adds them from the editor.

## Files

- `modules/features/software/noctalia/local-plugins/nothing-widgets.nix` —
  builds the plugin dir (luau, fonts, helper) and installs it to
  `~/.local/share/noctalia/plugins/nothing-widgets`.
- `modules/features/software/noctalia/local-plugins/nothing-widgets/` — plugin
  source (`plugin.toml`, one `*.luau` per widget, `lib/*.luau` shared style,
  `render.py`, fonts + OFL texts, `translations/en.json`).
- `plugins.nix` — add to `localPlugins` only. Like hotspot, enabling is via
  `[plugins].enabled` in `settings.toml` (the `noctalia msg plugins enable`
  loop only knows registry plugins). Builder's call.
- `settings.toml` — initial placements.

## Builder check — answered

- Scope is exactly the 19 upstream packages plus GitHub: Devices is upstream
  `phone`; World clock is a mode of `clock-digital`.
- Existing token: classic PAT, scope `repo`; GraphQL `viewer` query verified
  working (2026-12-05). User decision: keep it, read-only use, key
  `[github] access_token`.
- Glyph and Visualizer (user decision): a hidden `[[bar_widget]]` in the same
  plugin receives `onAudioSpectrum` and publishes it through plugin shared
  state; the desktop widgets read it. Idle when no audio plays; needs one
  bar slot (zero-width).

## Decisions taken as builder's calls (user may override)

- All 19 Nothing widgets plus GitHub are built, even where Noctalia has a
  built-in (clock, weather, media, sysmon), so the set is visually uniform.
  The old Unifont built-in widgets stay disabled.
- Weather location: Noctalia's location setting if the API exposes it,
  otherwise lat/lon widget settings.
- Glyph, Visualizer and Pet are built last.

## Verification

- `nix build` of the toplevel; `luau-compile` every `.luau`; `render.py` unit
  run per ring style; `grep` the store path to prove no token is present.
- Live: enable, place, screenshot each widget; `journalctl --user -u noctalia`
  must show no repeating warnings over 2 minutes.
