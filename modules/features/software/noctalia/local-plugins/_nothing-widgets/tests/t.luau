-- Minimal assertion helpers shared by the *_test.luau files.
local T = {}
local failures = 0
function T.eq(a, b, msg)
  if a ~= b then
    failures += 1
    print(("FAIL %s: expected %s, got %s"):format(msg, tostring(b), tostring(a)))
  end
end
function T.ok(v, msg) T.eq(not not v, true, msg) end
function T.done(name)
  if failures > 0 then error(name .. ": " .. failures .. " failure(s)") end
  print("ok " .. name)
end
return T
