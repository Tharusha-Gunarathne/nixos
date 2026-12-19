--!strict
-- Seven-day uptime log: max seconds of uptime seen per ISO date.
local M = {}

function M.record(log: { [string]: number }, date: string, seconds: number): { [string]: number }
  local out = table.clone(log)
  out[date] = math.max(out[date] or 0, seconds)
  local dates = {}
  for d in out do table.insert(dates, d) end
  table.sort(dates)
  for i = 1, #dates - 7 do out[dates[i]] = nil end
  return out
end

function M.hm(seconds: number): string
  local h = math.floor(seconds / 3600)
  local m = math.floor((seconds % 3600) / 60)
  if h == 0 then return m .. "m" end
  return h .. "h " .. m .. "m"
end

return M
