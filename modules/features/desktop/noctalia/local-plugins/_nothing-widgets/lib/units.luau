--!strict
-- Compact number formatting for the system widget.
local M = {}

-- Bytes per second -> "26 K" / "1.5 M" / "42 M".
function M.rate(bytesPerSec: number): string
  local k = bytesPerSec / 1024
  if k < 1024 then return string.format("%d K", math.floor(k + 0.5)) end
  local m = k / 1024
  if m < 10 then return string.format("%.1f M", m) end
  return string.format("%d M", math.floor(m + 0.5))
end

function M.pct(v: number?): string
  if v == nil then return "--" end
  return string.format("%d%%", math.floor(v + 0.5))
end

return M
