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

-- Per-key state: newest finished path, and the one being rendered.
local ready: { [string]: string } = {}
local pending: { [string]: string } = {}

local function resolve(colour: string): string
  if string.sub(colour, 1, 1) == "#" then return colour end
  return noctalia.getColor(colour) or "#ffffff"
end

-- spec: { key, kind, size, instance, colours = {name = role|hex}, ... }.
-- Returns a ui.image when a PNG is ready (else a sized empty box) and calls
-- onReady() once a new PNG lands.
function M.image(spec, onReady: (() -> ())?)
  local req = table.clone(spec)
  req.colours = {}
  for name, c in spec.colours or {} do req.colours[name] = resolve(c) end
  req.scale = req.scale or 2
  local key = (spec.instance or "w") .. "-" .. spec.key
  local hash = M.cacheKey(req)
  local dir = noctalia.pluginDataDir()
  local size = spec.size
  local function placeholder()
    return ui.box({ key = spec.key, width = size, height = size })
  end
  if not dir then return placeholder() end
  local path = dir .. "/" .. key .. "-" .. hash .. ".png"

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
      if pending[key] == path then pending[key] = nil end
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
