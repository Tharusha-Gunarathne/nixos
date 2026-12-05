--!strict
-- Read [github] access_token out of the repo's .env.local (TOML) text.
-- Deliberately tiny: one table, one key, quoted string value.
local M = {}

function M.parseToken(text: string?): string?
  if type(text) ~= "string" then return nil end
  local inGithub = false
  for line in string.gmatch(text .. "\n", "([^\n]*)\n") do
    local trimmed = string.match(line, "^%s*(.-)%s*$") or ""
    if string.sub(trimmed, 1, 1) == "#" or trimmed == "" then
      continue
    end
    local section = string.match(trimmed, "^%[([^%]]+)%]")
    if section then
      inGithub = string.match(section, "^%s*(.-)%s*$") == "github"
      continue
    end
    if inGithub then
      local value = string.match(trimmed, '^access_token%s*=%s*"([^"]*)"')
        or string.match(trimmed, "^access_token%s*=%s*'([^']*)'")
      if value then
        value = string.match(value, "^%s*(.-)%s*$")
        if value == "" then return nil end
        return value
      end
    end
  end
  return nil
end

return M
