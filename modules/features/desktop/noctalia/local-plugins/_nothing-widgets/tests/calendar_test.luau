local T = require("./t.luau")
local cal = require("../lib/calendar.luau")
-- leap years and month lengths
T.eq(cal.daysInMonth(2024, 2), 29, "2024 Feb leap")
T.eq(cal.daysInMonth(2026, 2), 28, "2026 Feb")
T.eq(cal.daysInMonth(1900, 2), 28, "1900 not leap")
T.eq(cal.daysInMonth(2000, 2), 29, "2000 leap")
T.eq(cal.daysInMonth(2026, 12), 31, "Dec")
T.eq(cal.daysInMonth(2026, 4), 30, "Apr")
-- weekday: 0 = Sunday
T.eq(cal.weekday(2026, 12, 5), 6, "2026-12-05 is Saturday")
T.eq(cal.weekday(2026, 12, 1), 2, "2026-12-01 is Tuesday")
T.eq(cal.weekday(2024, 2, 29), 4, "2024-02-29 is Thursday")
-- Monday-first grid for Dec 2026: 1st sits in column 2
local g = cal.grid(2026, 12, "monday")
T.eq(g[1][1], 0, "leading blank")
T.eq(g[1][2], 1, "1st under Tuesday")
T.eq(g[1][7], 6, "6th is Sunday")
T.eq(#g, 5, "Dec 2026 needs 5 weeks")
T.eq(g[5][4], 31, "31st Thursday")
T.eq(g[5][5], 0, "trailing blank")
-- Sunday-first grid
local s = cal.grid(2026, 12, "sunday")
T.eq(s[1][3], 1, "1st under Tuesday (sunday-first)")
-- Feb 2026 Monday-first starts on Sunday -> 5 rows, 1st in col 7
local f = cal.grid(2026, 2, "monday")
T.eq(f[1][7], 1, "Feb 1 2026 on Sunday")
T.eq(#f, 5, "Feb 2026 rows")
-- header letters
T.eq(table.concat(cal.weekdayLetters("monday")), "MTWTFSS", "monday letters")
T.eq(table.concat(cal.weekdayLetters("sunday")), "SMTWTFS", "sunday letters")
-- weekend detection by column
T.ok(cal.isWeekend(6, "monday") and cal.isWeekend(7, "monday"), "sat/sun weekend monday-first")
T.ok(cal.isWeekend(1, "sunday") and cal.isWeekend(7, "sunday"), "sun/sat weekend sunday-first")
T.ok(not cal.isWeekend(1, "monday"), "monday not weekend")
T.done("calendar_test")
