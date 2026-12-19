local T = require("./t.luau")
local up = require("../lib/uptime.luau")
-- rolls_week: keep per-day max seconds for the last 7 days only
local log = {}
log = up.record(log, "2026-12-01", 3600)
log = up.record(log, "2026-12-01", 1800)   -- lower: keep max
T.eq(log["2026-12-01"], 3600, "keeps the max per day")
for d = 2, 9 do log = up.record(log, string.format("2026-12-%02d", d), d * 100) end
local n = 0
for _ in log do n += 1 end
T.eq(n, 7, "only seven days kept")
T.eq(log["2026-12-01"], nil, "oldest dropped")
T.eq(log["2026-12-09"], 900, "newest kept")
T.eq(up.hm(47100), "13h 5m", "format hours/minutes")
T.eq(up.hm(59), "0m", "under a minute")
T.done("uptime_test")
