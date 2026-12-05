--!strict
-- Time formatting helpers shared by the clock widgets.
local M = {}

function M.hm(hour: number, minute: number, use24h: boolean): string
  local h = hour
  if not use24h then
    h = hour % 12
    if h == 0 then h = 12 end
  end
  return string.format("%02d:%02d", h, minute)
end

function M.ampm(hour: number): string
  return hour < 12 and "AM" or "PM"
end

-- Clockwise degrees from 12 o'clock.
function M.handAngles(hour: number, minute: number): { hour: number, minute: number }
  return { hour = (hour % 12) * 30 + minute * 0.5, minute = minute * 6 }
end

-- "America/New_York" -> "NEW YORK"; "" -> nil (local time).
function M.city(tz: string?): string?
  if not tz or tz == "" then return nil end
  local last = string.match(tz, "([^/]+)$") or tz
  return string.upper((string.gsub(last, "_", " ")))
end

return M
