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

function M.greeting(hour: number): string
  if hour >= 5 and hour < 12 then return "GOOD MORNING" end
  if hour >= 12 and hour < 17 then return "GOOD AFTERNOON" end
  if hour >= 17 and hour < 22 then return "GOOD EVENING" end
  return "GOOD NIGHT"
end

-- Fraction of the year elapsed at the start of day `yday` (1-based).
function M.dayOfYearFraction(yday: number, year: number): number
  local leap = (year % 4 == 0 and year % 100 ~= 0) or year % 400 == 0
  return (yday - 1) / (leap and 366 or 365)
end

return M
