local T = require("./t.luau")
local env = require("../lib/envtoken.luau")
-- parses_section
T.eq(env.parseToken('[user]\nname = "x"\n\n[github]\naccess_token = "ghp_abc123" # e.g. "ghp_..."\n'), "ghp_abc123", "parses [github] access_token")
-- ignores_other_tables
T.eq(env.parseToken('[other]\naccess_token = "nope"\n[github]\naccess_token = "yes"\n'), "yes", "takes the github table only")
T.eq(env.parseToken('[github]\n[other]\naccess_token = "nope"\n'), nil, "key under a later table ignored")
T.eq(env.parseToken('# [github]\n# access_token = "c"\n'), nil, "comments ignored")
-- empty_is_nil
T.eq(env.parseToken('[github]\naccess_token = ""\n'), nil, "empty is nil")
T.eq(env.parseToken('[github]\naccess_token = "  "\n'), nil, "blank is nil")
-- missing_is_nil
T.eq(env.parseToken(''), nil, "empty file")
T.eq(env.parseToken(nil), nil, "unreadable file")
T.eq(env.parseToken("[github]\naccess_token='single'\n"), "single", "single quotes")
T.done("envtoken_test")
