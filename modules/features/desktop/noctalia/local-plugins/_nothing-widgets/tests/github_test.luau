local T = require("./t.luau")
local gh = require("../lib/github.luau")
-- The Luau CLI has no io/json; run.sh converts fixtures/*.json to Luau tables.
local cal = require("./fixture_calendar")

-- grid_shape_53x7
local g = gh.toGrid(cal, 53)
T.eq(#g.weeks, 53, "53 week columns")
T.eq(#g.weeks[1], 7, "7 days per column")
T.eq(g.total, cal.data.viewer.contributionsCollection.contributionCalendar.totalContributions, "total")
T.eq(g.max, 12, "max day count")
T.eq(g.weeks[53][7], -1, "future days in the last week are -1 (hidden)")
T.eq(#gh.toGrid(cal, 20).weeks, 20, "keeps the newest N weeks")

-- year_total: only days dated in the given calendar year count
T.eq(gh.yearTotal(cal, 2026), 1104, "current-year total")
T.eq(gh.yearTotal(cal, 2025), 89, "previous-year days")
T.eq(gh.yearTotal(cal, 2012), 0, "year outside the calendar")

-- level_bounds
T.eq(gh.level(0, 12), 0, "zero is level 0")
T.eq(gh.level(1, 12), 1, "small is level 1")
T.eq(gh.level(12, 12), 4, "max is level 4")
T.eq(gh.level(99, 12), 4, "clamped")
T.eq(gh.level(5, 0), 0, "no max")

-- backoff_and_errors
local st = { interval = 1800, failures = 0 }
T.eq(gh.nextAttempt(st, 1000, true, 200), 2800, "ok waits a full interval")
T.eq(st.error, nil, "ok clears error")
T.eq(gh.nextAttempt(st, 1000, false, 401), 2800, "401 waits a full interval")
T.eq(st.error, "AUTH ERROR", "401 marks auth error")
st = { interval = 1800, failures = 0 }
T.eq(gh.nextAttempt(st, 0, false, 0), 60, "first network failure retries in 60s")
T.eq(gh.nextAttempt(st, 0, false, 0), 120, "second doubles")
for _ = 1, 10 do gh.nextAttempt(st, 0, false, 0) end
T.eq(gh.nextAttempt(st, 0, false, 0), 1800, "capped at interval")
T.eq(st.error, "OFFLINE", "network failure marks offline")
T.eq(gh.nextAttempt(st, 0, true, 200), 1800, "recovery")
T.eq(st.failures, 0, "recovery resets failures")
T.done("github_test")
