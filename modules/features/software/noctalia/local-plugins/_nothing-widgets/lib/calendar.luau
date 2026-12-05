--!strict
-- Month grid maths for the Calendar widget (pure, no shell API).
local M = {}

local LENGTHS = { 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 }

local function isLeap(y: number): boolean
  return (y % 4 == 0 and y % 100 ~= 0) or y % 400 == 0
end

function M.daysInMonth(year: number, month: number): number
  if month == 2 and isLeap(year) then return 29 end
  return LENGTHS[month]
end

-- Day of week, 0 = Sunday (Sakamoto's method).
local OFFSETS = { 0, 3, 2, 5, 0, 3, 5, 1, 4, 6, 2, 4 }
function M.weekday(year: number, month: number, day: number): number
  local y = month < 3 and year - 1 or year
  return (y + y // 4 - y // 100 + y // 400 + OFFSETS[month] + day) % 7
end

-- Weeks of the month as rows of 7 day numbers; 0 marks a blank cell.
function M.grid(year: number, month: number, weekStart: string?): { { number } }
  local shift = weekStart == "sunday" and 0 or 1
  local lead = (M.weekday(year, month, 1) - shift) % 7
  local days = M.daysInMonth(year, month)
  local rows = {}
  local row = {}
  for _ = 1, lead do table.insert(row, 0) end
  for d = 1, days do
    table.insert(row, d)
    if #row == 7 then
      table.insert(rows, row)
      row = {}
    end
  end
  if #row > 0 then
    while #row < 7 do table.insert(row, 0) end
    table.insert(rows, row)
  end
  return rows
end

function M.weekdayLetters(weekStart: string?): { string }
  if weekStart == "sunday" then
    return { "S", "M", "T", "W", "T", "F", "S" }
  end
  return { "M", "T", "W", "T", "F", "S", "S" }
end

-- Column (1-7) falls on Saturday or Sunday.
function M.isWeekend(col: number, weekStart: string?): boolean
  if weekStart == "sunday" then return col == 1 or col == 7 end
  return col >= 6
end

return M
