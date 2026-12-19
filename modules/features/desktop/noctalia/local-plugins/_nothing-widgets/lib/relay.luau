--!strict
-- Audio spectrum relay: parse the shell's CSV, throttle to 20 Hz, publish
-- idle once, and reduce bins to a few bands for the desktop widgets.
local M = {}

function M.parse(valuesCsv: string?, stateCsv: string?): { active: boolean, values: { number } }
  local values = {}
  for v in string.gmatch(valuesCsv or "", "[^,]+") do
    table.insert(values, math.clamp(tonumber(v) or 0, 0, 1))
  end
  local active = string.sub(stateCsv or "", 1, 1) == "1" and #values > 0
  return { active = active, values = values }
end

export type Relay = { last: number, wasActive: boolean }

function M.new(): Relay
  return { last = -math.huge, wasActive = false }
end

function M.shouldPublish(r: Relay, nowMs: number, active: boolean): boolean
  if not active then
    if r.wasActive or r.last == -math.huge then
      r.wasActive = false
      r.last = nowMs
      return true
    end
    return false
  end
  if not r.wasActive or nowMs - r.last >= 50 then
    r.wasActive = true
    r.last = nowMs
    return true
  end
  return false
end

function M.bands(values: { number }, k: number): { number }
  local out = {}
  if #values == 0 then
    for i = 1, k do out[i] = 0 end
    return out
  end
  for i = 1, k do
    local a = math.floor((i - 1) * #values / k) + 1
    local b = math.max(a, math.floor(i * #values / k))
    local sum = 0
    for j = a, b do sum += values[j] end
    out[i] = sum / (b - a + 1)
  end
  return out
end

return M
