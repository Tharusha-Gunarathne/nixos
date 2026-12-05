--!strict
-- WMO weather codes and Noctalia's cached Open-Meteo snapshot.
local M = {}

local LABELS: { { number | string } } = {
  { 0, "Clear" }, { 1, "Mostly Clear" }, { 2, "Partly Cloudy" }, { 3, "Cloudy" },
  { 45, "Fog" }, { 48, "Fog" }, { 51, "Drizzle" }, { 53, "Drizzle" }, { 55, "Drizzle" },
  { 56, "Drizzle" }, { 57, "Drizzle" }, { 61, "Rain" }, { 63, "Rain" }, { 65, "Heavy Rain" },
  { 66, "Rain" }, { 67, "Rain" }, { 71, "Snow" }, { 73, "Snow" }, { 75, "Heavy Snow" },
  { 77, "Snow" }, { 80, "Showers" }, { 81, "Showers" }, { 82, "Showers" }, { 85, "Snow" },
  { 86, "Snow" }, { 95, "Thunder" }, { 96, "Thunder" }, { 99, "Thunder" },
}

function M.label(code: number): string
  for _, pair in LABELS do
    if pair[1] == code then return pair[2] :: string end
  end
  return "Unknown"
end

function M.glyph(code: number, isDay: boolean): string
  if code <= 1 then return isDay and "sun" or "moon" end
  if code <= 3 then return "cloud" end
  if code == 45 or code == 48 then return "mist" end
  if code >= 95 then return "cloud-storm" end
  if (code >= 71 and code <= 77) or code == 85 or code == 86 then return "snowflake" end
  return "cloud-rain"
end

function M.read(snapshot: any): { temp: number, hi: number, lo: number, label: string, glyph: string }?
  if type(snapshot) ~= "table" or type(snapshot.current) ~= "table" then return nil end
  local cur = snapshot.current
  if type(cur.temperature_c) ~= "number" or type(cur.weather_code) ~= "number" then return nil end
  local day = type(snapshot.forecast_days) == "table" and snapshot.forecast_days[1] or {}
  local function r(v) return math.floor(v + 0.5) end
  return {
    temp = r(cur.temperature_c),
    hi = r(day.temperature_max_c or cur.temperature_c),
    lo = r(day.temperature_min_c or cur.temperature_c),
    label = M.label(cur.weather_code),
    glyph = M.glyph(cur.weather_code, cur.is_day ~= false),
  }
end

return M
