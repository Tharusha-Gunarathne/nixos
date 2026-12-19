--!nonstrict
-- GitHub contribution calendar: query, grid shaping, levels and backoff.
-- Pure functions; the widget owns I/O.
local M = {}

M.QUERY = "{ viewer { contributionsCollection { contributionCalendar "
  .. "{ totalContributions weeks { contributionDays { contributionCount date weekday } } } } } }"

-- weeks[w][day] = count, day 1..7 = Sunday..Saturday; -1 for days not in
-- the calendar yet (rest of the current week), so they can be hidden.
function M.toGrid(json, keepWeeks: number)
  local cal = json.data.viewer.contributionsCollection.contributionCalendar
  local all = {}
  local max = 0
  for _, week in cal.weeks do
    local col = { -1, -1, -1, -1, -1, -1, -1 }
    for _, day in week.contributionDays do
      col[day.weekday + 1] = day.contributionCount
      if day.contributionCount > max then max = day.contributionCount end
    end
    table.insert(all, col)
  end
  local first = math.max(1, #all - keepWeeks + 1)
  local weeks = {}
  for i = first, #all do table.insert(weeks, all[i]) end
  return { weeks = weeks, total = cal.totalContributions, max = max }
end

-- Contributions on days dated in `year`. The API calendar is a rolling
-- 365 days, so its totalContributions spans two years.
function M.yearTotal(json, year: number): number
  local cal = json.data.viewer.contributionsCollection.contributionCalendar
  local prefix = tostring(year) .. "-"
  local sum = 0
  for _, week in cal.weeks do
    for _, day in week.contributionDays do
      if string.sub(day.date, 1, #prefix) == prefix then
        sum += day.contributionCount
      end
    end
  end
  return sum
end

-- 0 for no contributions, otherwise 1..4 relative to the busiest day.
function M.level(count: number, max: number): number
  if count <= 0 or max <= 0 then return 0 end
  return math.clamp(math.ceil(4 * count / max), 1, 4)
end

-- Next attempt time after a fetch. state = { interval, failures, error }.
-- status 0 means the request never got an HTTP answer.
function M.nextAttempt(state, now: number, ok: boolean, status: number): number
  if ok then
    state.failures = 0
    state.error = nil
    return now + state.interval
  end
  if status == 401 or status == 403 then
    state.failures = 0
    state.error = "AUTH ERROR"
    return now + state.interval
  end
  state.failures = (state.failures or 0) + 1
  state.error = "OFFLINE"
  return now + math.min(state.interval, 60 * 2 ^ (state.failures - 1))
end

return M
