# Nothing Widgets for Noctalia — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** One local Noctalia plugin, `tharusha-gunarathne/nothing-widgets`, that ports the 19 Nothing KDE widgets plus a GitHub contributions widget to Umbriel desktop widgets in the Nothing design language, coloured by Noctalia theme roles.

**Architecture:** Each widget is a `[[desktop_widget]]` Luau entry rendering a native `ui.*` flex tree from shared style helpers. Round elements (rings, analog face, visualizer) come from `render.py` (Pillow) as cached PNGs. Device batteries come from `devices.py` (stdlib, JSON on stdout). A hidden `[[widget]]` bar entry relays `onAudioSpectrum` into `noctalia.state`. Nix assembles plugin source + pinned upstream fonts + pinned Pillow Python into one store dir installed under `~/.local/share/noctalia/plugins/nothing-widgets`.

**Tech Stack:** Noctalia v5.6.0 plugin API 59 (Luau), Python 3 + Pillow (nixpkgs), Nix/home-manager, `luau` + `luau-compile` CLI for tests, `python -m unittest`.

**Spec:** `docs/superpowers/specs/2026-12-05-nothing-widgets-design.md`

## Global Constraints

- Plugin id `tharusha-gunarathne/nothing-widgets`; `plugin_api = 59`; license GPL-3.0-or-later (upstream is GPL-3.0).
- Colours: only Noctalia roles (`primary`, `on_surface`, `on_surface_variant`, `surface_container`, `outline_variant`, `error`) in `ui.*` props. Hex only inside `render.py`, resolved at render time via `noctalia.getColor(role)`.
- Fonts from upstream commit `156f19ab9f4e499d341475bbf891985e0d5d865a` of `github:Contraill/Nothing-Kde-Theme` (`widgets/shared/fonts`), `fetchFromGitHub` hash `sha256-6fSKOXwqPY6RD6helHJ1NlmYlOKFMTXHLsmOAWz6h7E=`. Ship OFL texts alongside.
- GitHub token: read at runtime from `<repoRoot>/.env.local`, table `[github]`, key `access_token`. Never written to store, repo, settings, logs, or screen. Username never rendered.
- No warning may repeat per tick in `journalctl --user -u noctalia`.
- `render.py` / `devices.py` run only via `noctalia.runAsync` with the pinned Python absolute path; never a persistent process.
- NVIDIA dGPU: call `noctalia.setGpuMonitoring(true)` only while the System widget shows GPU, never just to probe.
- Placement/enable goes in `modules/features/software/noctalia/settings.toml` (`[plugins].enabled`, `[desktop_widgets]`), like hotspot. The `noctalia-sync` service mirrors it live.

## Review Focus

1. GitHub token missing, empty, revoked (HTTP 401) or network down → card shows `NO TOKEN` / `AUTH ERROR` / last cached grid with stale marker; no request faster than refresh interval. Test: `tests/github_test.luau::backoff_and_errors`.
2. Device disappears between polls (earbuds put in case, phone out of Wi-Fi) → removed from card next poll, no stale ring, no error log. Test: `tests/test_devices.py::test_device_vanishes`.
3. Palette changes (wallpaper switch) → rings re-render once with new `primary`; native parts update with no re-render. Test: `tests/test_render.py::test_cache_key_includes_colours`.
4. Widget resized very small in editor → content scales down, never overflows or throws. Test: `tests/style_test.luau::scale_clamps`.
5. Second output (HDMI-A-3) connected → each instance renders independently; ring PNGs keyed per instance. Test: `tests/test_render.py::test_cache_key_includes_instance`.

---

## File Structure

All new plugin files live in `modules/features/software/noctalia/local-plugins/_nothing-widgets/` (leading `_` keeps import-tree from scanning it). Paths below are relative to that dir unless absolute.

| File | Responsibility |
|---|---|
| `plugin.toml` | Manifest: one `[[desktop_widget]]` per widget, `[[widget]] id="audio-relay"`, settings |
| `translations/en.json` | Labels for all settings |
| `lib/style.luau` | Design tokens + `card`, `caption`, `dotText`, `dotBar`, `dotGrid`, `ring` (image wrapper), `scale` |
| `lib/dotfont.luau` | 5x7 dot-matrix glyph table for digits/A-Z/`:%`, `toGrid(text) -> {{bool}}` |
| `lib/render.luau` | `ringImage(spec) -> UiNode` calling `render.py` async with hash-keyed cache |
| `lib/envtoken.luau` | `parseToken(tomlText) -> string?` (pure) |
| `lib/github.luau` | `query`, `toGrid(calendarJson) -> {weeks}`, `level(count, max) -> 0..4`, backoff state (pure) |
| `render.py` | Pillow renderer: `ring`, `analog`, `radial` kinds; JSON request → PNG + size JSON |
| `devices.py` | Collect UPower + BlueZ + KDE Connect batteries → JSON list |
| `widgets/<name>.luau` | One entry per widget (names in Task table below) |
| `audio-relay.luau` | Bar entry: zero-width, relays spectrum to `noctalia.state` key `spectrum` |
| `tests/*.luau`, `tests/test_*.py` | Unit tests (run by `tests/run.sh`) |
| `modules/features/software/noctalia/plugins.nix` | Build derivation, add to `localPlugins` |
| `modules/features/software/noctalia/settings.toml` | Enable + placements |

---

### Task 1: Plugin skeleton, Nix packaging, test harness

**Files:**
- Create: `plugin.toml`, `translations/en.json`, `tests/run.sh`, `widgets/hello.luau` (temporary; deleted in Task 3)
- Modify: `modules/features/software/noctalia/plugins.nix` (`localPlugins`, new `nothingWidgets` derivation)

**Interfaces:**
- Produces: store dir `nothingWidgets` with `fonts/` (NothingDots.ttf, NothingDotsLight.ttf, NothingSerif.ttf, NothingSerifLight.ttf, NothingSerifText.ttf, SpaceGrotesk.ttf + OFL), placeholder `@python@` in any file replaced by `${pkgs.python3.withPackages (ps: [ps.pillow])}/bin/python3`, placeholder `@envfile@` replaced by `${config.myConfig.repoRoot}/.env.local`.
- Produces: `tests/run.sh` runs `luau-compile --null` on every `*.luau`, `luau tests/*_test.luau`, `python3 -I -m unittest discover -s tests`. Exit 0 only if all pass.

- [ ] **Step 1:** Write `tests/run.sh`; run it with an empty `tests/` → expect "0 tests" OK.
- [ ] **Step 2:** Write `plugin.toml` (id, name "Nothing Widgets", version "0.1.0", plugin_api 59, author "tharusha-gunarathne", one `[[desktop_widget]] id="hello" entry="widgets/hello.luau"`). `hello.luau` renders a `style`-free card with label "HELLO" in `primary`.
- [ ] **Step 3:** Add derivation in `plugins.nix`: `pkgs.runCommand "noctalia-nothing-widgets"` copies `./local-plugins/_nothing-widgets`, copies fonts from the pinned `fetchFromGitHub`, runs `substituteInPlace` for `@python@` and `@envfile@` across `*.luau`. Add `nothing-widgets = "${nothingWidgets}";` to `localPlugins`.
- [ ] **Step 4:** Build: `NIXOS_LOCAL_CONFIG="$PWD/.env.local" nix build --impure --no-link .#nixosConfigurations.nixos.config.system.build.toplevel`. Expected: success; `nix-store -qR <out> | grep nothing-widgets` lists the dir; `grep -r ghp_ <plugin store dir>` prints nothing.
- [ ] **Step 5:** Commit `feat(noctalia): scaffold nothing-widgets plugin`.

### Task 2: Shared style, dot font, ring renderer

**Files:** Create `lib/style.luau`, `lib/dotfont.luau`, `lib/render.luau`, `render.py`, `tests/style_test.luau`, `tests/dotfont_test.luau`, `tests/test_render.py`

**Interfaces:**
- Produces `style`: `TOKENS = {radius=24, pad=16, gap=10, cardFill="surface_container", cardBorder="outline_variant", fg="on_surface", dim="on_surface_variant", accent="primary", danger="error"}`; `card(props, children) -> UiNode`; `caption(text, size?) -> UiNode` (Space Grotesk, uppercase, letterSpacing via spaced text); `dotText(text, dotPx, color?) -> UiNode`; `dotBar(fraction, dots, color?) -> UiNode`; `dotGrid(cells: {{number}}, dotPx, gap, colourFor: (v) -> string) -> UiNode`; `scale(boxW, boxH, designW, designH) -> number` clamped to `[0.4, 3]`; fonts via `noctalia.loadFont` once at require.
- Produces `dotfont.toGrid(text: string) -> {{boolean}}` 7 rows, 5 cols per glyph + 1 col gap; unknown chars render blank.
- Produces `render.ringImage({key, value: 0..1, dots: int, size: px, colours: {on, off}, label?}) -> UiNode` — returns last PNG (or a sized empty box) and launches `@python@ render.py` when `sha1(json(spec))` is new. PNG path `pluginDataDir()/<instance>-<sha>.png`; keeps the newest 2 per key.
- Produces `render.py --request <json> --output <png>` printing `{"width":w,"height":h}`; kinds `ring` (dotted circle, `dots` dots, first `round(value*dots)` in `on`), `analog` (Task 5), `radial` (Task 7).

- [ ] **Step 1: Failing tests.** `style_test.luau::scale_clamps` (`scale(10,10,200,200)==0.4`, `scale(2000,2000,200,200)==3`, `scale(200,200,200,200)==1`). `dotfont_test.luau::digit_eight` (row 1 of "8" = `{false,true,true,true,false}`), `unknown_blank`. `test_render.py::test_ring_dot_count` (ring 40 dots, value .25 → exactly 10 `on`-coloured blobs counted by connected components), `test_cache_key_includes_colours`, `test_cache_key_includes_instance` (key fn `cache_key(spec)` in render.py mirrored by Luau).
- [ ] **Step 2:** Run `tests/run.sh` → FAIL (modules missing).
- [ ] **Step 3:** Implement. Dot glyphs: copy shapes from upstream NothingDots visually for 0-9, A-Z, `:`, `%`, `.`, `-`, `/`.
- [ ] **Step 4:** `tests/run.sh` → PASS.
- [ ] **Step 5:** Commit `feat(nothing-widgets): shared style, dot font, ring renderer`.

### Task 3: Devices widget (upstream `phone`)

**Files:** Create `devices.py`, `widgets/devices.luau`, `tests/test_devices.py`, `tests/fixtures/{upower_bat.txt,upower_enum.txt,busctl_bluez.json,kdeconnect.json}`. Delete `widgets/hello.luau`; manifest entry `id="devices"`.

**Interfaces:**
- Consumes: `style.card/caption`, `render.ringImage`.
- Produces `devices.py` stdout: `[{"id": str, "name": str, "kind": "laptop"|"phone"|"headphones"|"earbuds"|"mouse"|"keyboard"|"other", "percent": int, "charging": bool}]`, laptop first, then phone, then by name. Sources: `upower -e` + `upower -i` (battery_*, headset_*, mouse_*, keyboard_*, skip line_power and DisplayDevice); `busctl --json=short call org.bluez` ObjectManager `GetManagedObjects` for `org.bluez.Battery1` on Connected devices not already from UPower (match by MAC in native-path); KDE Connect via `busctl --user --json=short get-property org.kde.kdeconnect /modules/kdeconnect/devices/<id>/battery org.kde.kdeconnect.device.battery charge isCharging` for reachable devices. Any source failing → skipped silently.
- Settings: `poll_seconds` int default 60 (min 15).

- [ ] **Step 1: Failing tests** in `test_devices.py` with fixtures captured from this machine (strip serials): `test_laptop_parsed` (BAT1 → kind laptop, 79, charging True for `pending-charge`/`charging`), `test_bluez_dedup`, `test_kdeconnect_phone`, `test_device_vanishes` (second collect with fewer fixtures → shorter list), `test_source_failure_skipped`.
- [ ] **Step 2:** Run → FAIL.
- [ ] **Step 3:** Implement `devices.py` (subprocess runner injectable for tests). `devices.luau`: `runAsync` every `poll_seconds`, render row of up to 4 columns (ring 64px design-size with `%` in NothingDots, device icon glyph, name caption ellipsized 12 chars); ring `on` colour `error` when ≤20 % and not charging; charging adds accent bolt glyph. Empty list → caption "NO DEVICES".
- [ ] **Step 4:** `tests/run.sh` → PASS; rebuild; enable plugin + place widget (Task 9 placement values) and screenshot with `grim -o eDP-1`; laptop and phone rings visible.
- [ ] **Step 5:** Commit `feat(nothing-widgets): devices battery widget`.

### Task 4: GitHub contributions widget

**Files:** Create `lib/envtoken.luau`, `lib/github.luau`, `widgets/github.luau`, `tests/envtoken_test.luau`, `tests/github_test.luau`, `tests/fixtures/calendar.json`.

**Interfaces:**
- Produces `envtoken.parseToken(text) -> string?`: finds `[github]` table, `access_token = "..."`, ignores comments and other tables; empty string → nil.
- Produces `github.QUERY` = `{ viewer { contributionsCollection { contributionCalendar { totalContributions weeks { contributionDays { contributionCount date weekday } } } } } }`; `github.toGrid(json) -> {weeks: {{number}}, total: number, max: number}`; `github.level(count, max) -> 0..4` (0 when count 0, else ceil(4*count/max)); `github.nextAttempt(state, now, ok, status) -> number` (ok → now+interval; 401/403 → now+interval and `state.error="AUTH ERROR"`; network → min(interval, 2^n*60)).
- Settings: `refresh_minutes` int default 30 (min 10), `weeks` int default 53 (min 8, max 53).
- Cache: `pluginDataDir()/github.json` (calendar only, no token, no login).
- Render: caption "CONTRIBUTIONS" left, total in NothingDots right; `dotGrid` 7 rows × `weeks` cols, levels → `on_surface` α .12 / `primary` α .35/.55/.8/1.0 (via `opacity` on boxes); stale (>2× interval) → small `dim` dot after title.

- [ ] **Step 1: Failing tests**: `envtoken_test` (`parses_section`, `ignores_other_tables`, `empty_is_nil`, `missing_is_nil`); `github_test` (`grid_shape_53x7`, `level_bounds`, `backoff_and_errors`).
- [ ] **Step 2:** Run → FAIL.
- [ ] **Step 3:** Implement; `widgets/github.luau` reads `@envfile@` with `noctalia.readFile` each refresh (never logs content), `noctalia.http` POST `https://api.github.com/graphql`, headers `Authorization: bearer <t>`, `User-Agent: noctalia-nothing-widgets`.
- [ ] **Step 4:** `tests/run.sh` → PASS. Rebuild; live: grid shows; `journalctl --user -u noctalia --since -5min | grep -c -i -E 'ghp_|bearer'` → 0; `grep -rl ghp_ ~/.local/state/noctalia` → nothing.
- [ ] **Step 5:** Commit `feat(nothing-widgets): github contributions widget`.

### Task 5: System, clocks, date

**Files:** Create `widgets/system.luau`, `widgets/clock_digital.luau`, `widgets/clock_large.luau`, `widgets/clock_analog.luau`, `widgets/date.luau`; extend `render.py` with `analog`; tests `tests/test_render.py::test_analog_hands`, `tests/clock_test.luau`.

**Interfaces:**
- `system`: CPU + memory rings (`systemStats()`), CPU temp, net down/up (KB/s, `K`/`M` suffix); setting `show_gpu` bool default false (toggles `setGpuMonitoring`). Upstream look: two rings side by side, captions CPU / MEMORY, footer row.
- `clock_digital`: dotText HH:MM with colon in `primary`, date line Space Grotesk above; settings `use_24h` default true, `timezone` string default "" (world mode: shows tz city caption when set).
- `clock_large`: stacked HH / MM dot digits.
- `clock_analog`: `render.py analog` (face ticks `on_surface`, hour/min hands `on_surface`, second dot `primary`), re-render per minute.
- `date`: weekday short in Nothing Serif `primary` top-right, day number Nothing Serif large, folded-corner box bottom-right.
- `clock_test.luau::formats_12h_24h`, `test_analog_hands` (hand angle at 03:00 = 90° ±1 via pixel probe).

- [ ] Steps 1–5 as Task 2 pattern (failing tests → FAIL → implement → PASS + rebuild + screenshot → commit `feat(nothing-widgets): system, clocks, date`).

### Task 6: Weather, media, photo, note, greeting, uptime, progress, focus timer, toggles

**Files:** `widgets/{weather,media,photo,note,greeting,uptime,progress,pomodoro,toggles}.luau`, `tests/weather_test.luau`, `tests/uptime_test.luau`, `tests/pomodoro_test.luau`.

**Interfaces / decisions:**
- `weather`: Open-Meteo `api.open-meteo.com/v1/forecast?latitude=&longitude=&current=temperature_2m,weather_code&daily=temperature_2m_max,temperature_2m_min&timezone=auto`; coordinates from settings `latitude`/`longitude` (number, default 0 = unset → one-shot lookup `https://ipapi.co/json/`, cached in pluginDataDir); refresh 30 min; layout = pill (dot weather icon + condition) over two circles (temp, ↑hi ↓lo). `weather_test::code_to_label` (0→"Clear", 61→"Rain", 95→"Thunder").
- `media`: `noctalia.mediaPlayer()`; art via `ui.image` else dot-matrix note; buttons prev/play/next via `noctalia.runAsync({"playerctl", ...})` only if `playerctl` exists, else hide controls.
- `photo`: setting `image_path` (file); rounded `ui.image` fit cover.
- `note`: setting `text` (string, multiline); caption "NOTE" in `primary`.
- `greeting`: GOOD MORNING (5–11) / AFTERNOON (12–16) / EVENING (17–21) / NIGHT; dot text + time.
- `uptime`: `/proc/uptime`; per-day max uptime appended to `pluginDataDir()/uptime.json` (7 days); bar per weekday, today `primary`. `uptime_test::rolls_week`.
- `progress`: ring of day-of-year fraction, caption `DAY n` + year (`render.ringImage`).
- `pomodoro`: state machine focus 25 / break 5 (settings), `noctalia.state` persistence across re-render, ring + reset/play/skip buttons. `pomodoro_test::transitions`.
- `toggles`: Wi-Fi (`nmcli radio wifi on|off`), Bluetooth (`bluetoothctl power on|off`), airplane (`rfkill block|unblock all`), sound mute (`wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle`); volume dotted bar from `wpctl get-volume`. Check command existence once; missing → button disabled.

- [ ] Steps 1–5 per widget group (tests → FAIL → implement → PASS + rebuild + screenshot → commit `feat(nothing-widgets): <group>`). Groups: (weather, media, photo, note), (greeting, uptime, progress), (pomodoro, toggles).

### Task 7: Audio relay, Glyph, Visualizer

**Files:** `audio-relay.luau`, `widgets/glyph.luau`, `widgets/visualizer.luau`, `render.py` kind `radial`, `tests/test_render.py::test_radial_bar_count`, `tests/relay_test.luau`.

**Interfaces:**
- `audio-relay` (`[[widget]] id="audio-relay"`): renders an empty 0-width row; `onAudioSpectrum(valuesCsv, stateCsv)` → `noctalia.state.set("spectrum", {active: bool, values: {number}, t: nowMs})`, throttled to 20 Hz; inactive → sets once `{active=false}` and stops writing.
- `visualizer`: radial bars from `render.py radial` at most 10 fps while active (`setNeedsFrameTick(active)`); idle → static ring of short bars.
- `glyph`: N light strips (setting `lights` 1–6) as rounded boxes whose opacity follows band energy; idle → all at .15.
- `relay_test::throttle_and_idle` (pure throttle fn).
- Bar slot: add `"tharusha-gunarathne/nothing-widgets:audio-relay"` to end of `[bar.default].end` in settings.toml.

- [ ] Steps 1–5 (commit `feat(nothing-widgets): audio relay, glyph, visualizer`). Live check: `top -b -n 3 -d 2 -p $(pidof noctalia)` CPU with music stopped within 1 % of baseline before the change.

### Task 8: Glyph Matrix and Pet

**Files:** `widgets/glyphmatrix.luau`, `widgets/pet.luau`, `lib/pets.luau` (frames), `tools/extract_pets.py` (dev-only, not shipped), `tests/glyphmatrix_test.luau`.

**Interfaces:**
- `glyphmatrix`: 25×25 `dotGrid`, cells outside circle radius 12.5 hidden; modes setting `mode` = `clock` | `smiley` (default clock, uses `dotfont`). `glyphmatrix_test::circle_mask_count` (visible cells = 489 ±8, i.e. π·12.5²).
- `pet`: dot-matrix cat frames from upstream `widgets/packages/pet/contents/ui/everything/EveryPet.qml` converted by `tools/extract_pets.py` into `lib/pets.luau` (`{cat={frames={{{0..3}}}}}`, palette indices → `on_surface` α levels); blink frame every 6 s; setting `animal` = cat | dog | hamster | robot (only those present upstream).

- [ ] Steps 1–5 (commit `feat(nothing-widgets): glyph matrix and pet`).

### Task 9: Desktop placement, full verification

**Files:** Modify `modules/features/software/noctalia/settings.toml`.

- Enable: append `"tharusha-gunarathne/nothing-widgets"` to `[plugins].enabled`.
- Place on eDP-1 (placement 1706×1066), ids `desktop-widget-0000000000000007`…: date (cx 230 cy 210, 200×200), weather (cx 230 cy 430, 200×200), system (cx 230 cy 660, 220×220), devices (cx 1470 cy 210, 340×150), github (cx 1400 cy 430, 480×150), pomodoro (cx 1470 cy 660, 220×220). ClearClock unchanged. Append ids to `widget_order`.

- [ ] **Step 1:** Edit settings.toml; `python3 -c "import tomllib; tomllib.load(open(...,'rb'))"` passes.
- [ ] **Step 2:** `tests/run.sh` → PASS; toplevel build passes; `grep -r ghp_ $(nix-store -qR <toplevel> | grep nothing-widgets)` → nothing.
- [ ] **Step 3:** Live (after user runs `nix-switch`): screenshot desktop with windows minimised via workspace switch to empty workspace; every placed widget renders; `journalctl --user -u noctalia --since -2min | grep WRN | sort | uniq -c` shows no line from this plugin with count > 2.
- [ ] **Step 4:** Commit `feat(noctalia): place nothing widgets on desktop`.
