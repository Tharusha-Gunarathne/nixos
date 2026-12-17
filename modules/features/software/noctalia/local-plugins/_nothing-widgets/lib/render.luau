--!nonstrict
-- Round elements (dotted rings, analog face, radial bars) drawn by render.py
-- into PNGs under pluginDataDir, keyed by a hash of everything that affects
-- the pixels so an unchanged request is never re-rendered.
local M = {}

local PYTHON = "@python@"

-- Deterministic text form of a spec: keys sorted, numbers rounded.
local function canon(v): string
  local t = type(v)
  if t == "table" then
    local keys = {}
    for k in v do table.insert(keys, tostring(k)) end
    table.sort(keys)
    local parts = {}
    for _, k in keys do
      local val = v[k]
      if val == nil then val = v[tonumber(k)] end
      table.insert(parts, k .. "=" .. canon(val))
    end
    return "{" .. table.concat(parts, ",") .. "}"
  elseif t == "number" then
    return string.format("%.4f", v)
  end
  return tostring(v)
end

-- FNV-1a 32-bit over the canonical spec, as 8 hex chars.
function M.cacheKey(spec): string
  local text = canon(spec)
  local h = 0x811c9dc5
  for i = 1, #text do
    h = bit32.bxor(h, string.byte(text, i))
    -- 32-bit multiply without float overflow: split the prime 0x01000193.
    h = (bit32.lshift(h, 24) + h * 0x193) % 0x100000000
  end
  return string.format("%08x", h)
end

-- Per-load token: two placements of one widget (e.g. on two outputs) are
-- separate script loads, so their PNGs never collide or delete each other.
M.INSTANCE = string.format("%08x", math.random(0, 0x7fffffff))

-- Snap ring values to whole dots so a value that lights the same dots
-- reuses the same PNG (CPU % or a running timer would otherwise spawn a
-- render every tick).
function M.normalize(spec)
  local req = table.clone(spec)
  if req.kind == "ring" and req.dots and req.value then
    req.value = math.floor(math.clamp(req.value, 0, 1) * req.dots + 0.5) / req.dots
  end
  return req
end

-- Files in `files` that belong to ring/face `key` (any instance) other than `keep`.
function M.stale(files: { string }, key: string, keep: string): { string }
  local out = {}
  local suffix = "-" .. key .. "-"
  for _, f in files do
    if f ~= keep and string.sub(f, -4) == ".png" and string.find(f, suffix, 1, true) then
      table.insert(out, f)
    end
  end
  return out
end

-- Per-key state: newest finished path, and the one being rendered.
local ready: { [string]: string } = {}
local pending: { [string]: string } = {}
local pruned: { [string]: boolean } = {}

local function prune(dir: string, key: string, keepName: string)
  local files = noctalia.listDir(dir)
  if not files then return end
  for _, f in M.stale(files, key, keepName) do
    -- Only other sessions' files and this instance's older ones; a live
    -- sibling instance's current file has a different token and stays
    -- until that session ends (its own prune removes it next load).
    if string.sub(f, 1, #M.INSTANCE) == M.INSTANCE or not pruned["@" .. string.sub(f, 1, 8)] then
      noctalia.removeFile(dir .. "/" .. f)
    end
  end
end

-- Palette roles this script has baked into PNGs. The shell recolours
-- ui nodes live, but a PNG keeps the hex it was drawn with, and Noctalia
-- exposes no palette-changed callback to scripts, so ring widgets poll
-- paletteChanged() on a short tick and redraw when it reports true.
local usedRoles: { [string]: boolean } = {}
local lastPalette: string? = nil

local function resolve(colour: string): string
  if string.sub(colour, 1, 1) == "#" then return colour end
  usedRoles[colour] = true
  return noctalia.getColor(colour) or "#ffffff"
end

-- Signature of every palette role used so far plus the widget's colour
-- settings; pure over (roles, getColor, getConfig) so it is testable.
function M.paletteSignature(roles: { [string]: boolean }, getColor, getConfig): string
  local names = {}
  for r in roles do table.insert(names, r) end
  table.sort(names)
  local parts = {}
  for _, r in names do table.insert(parts, r .. "=" .. tostring(getColor(r))) end
  for _, k in { "accent_color", "card_color", "card_opacity", "corner_radius" } do
    table.insert(parts, k .. "=" .. tostring(getConfig(k)))
  end
  return table.concat(parts, ";")
end

-- True once each time the resolved palette (or a colour setting) differs
-- from the previous call. The first call only records a baseline.
function M.paletteChanged(): boolean
  local sig = M.paletteSignature(usedRoles, noctalia.getColor, noctalia.getConfig)
  if lastPalette == nil or sig == lastPalette then
    lastPalette = sig
    return false
  end
  lastPalette = sig
  return true
end

-- Tick period for the palette check: a few getColor lookups, no redraw.
M.PALETTE_TICK_MS = 2000

-- spec: { key, kind, size, instance, colours = {name = role|hex}, ... }.
-- Returns a ui.image when a PNG is ready (else a sized empty box) and calls
-- onReady() once a new PNG lands.
function M.image(spec, onReady: (() -> ())?)
  local req = M.normalize(spec)
  req.colours = {}
  for name, c in spec.colours or {} do req.colours[name] = resolve(c) end
  req.scale = req.scale or 2
  req.instance = nil
  local key = (spec.instance or M.INSTANCE) .. "-" .. spec.key
  local hash = M.cacheKey(req)
  local dir = noctalia.pluginDataDir()
  local size = spec.size
  local function placeholder()
    return ui.box({ key = spec.key, width = size, height = size })
  end
  if not dir then return placeholder() end
  local path = dir .. "/" .. key .. "-" .. hash .. ".png"

  local name = key .. "-" .. hash .. ".png"
  if not pruned[key] then
    pruned[key] = true
    prune(dir, spec.key, name)
  end
  if ready[key] == path then
    return ui.image({ key = spec.key, path = path, width = size, height = size, fit = "contain" })
  end
  if noctalia.fileExists(path) then
    local old = ready[key]
    ready[key] = path
    if old and old ~= path then noctalia.removeFile(old) end
    return ui.image({ key = spec.key, path = path, width = size, height = size, fit = "contain" })
  end
  if pending[key] ~= path then
    pending[key] = path
    local ok = noctalia.runAsync({ PYTHON, "-I", noctalia.pluginDir() .. "/render.py",
      "--request", noctalia.json.encode(req), "--output", path }, function(result)
      if pending[key] == path then
        pending[key] = nil
      elseif result.exitCode == 0 then
        -- A newer request replaced this one while it rendered: drop it.
        noctalia.removeFile(path)
        return
      end
      if result.exitCode ~= 0 then
        noctalia.log("render.py failed: " .. (result.stderr or ""))
        return
      end
      if onReady then onReady() end
    end)
    if not ok then pending[key] = nil end
  end
  local last = ready[key]
  if last then
    return ui.image({ key = spec.key, path = last, width = size, height = size, fit = "contain" })
  end
  return placeholder()
end

return M
