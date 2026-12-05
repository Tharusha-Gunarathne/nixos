#!/usr/bin/env bash
# Test runner for the nothing-widgets plugin.
#   1. luau-compile --null every shipped .luau (syntax gate)
#   2. luau tests/*_test.luau (pure-module unit tests)
#   3. python -m unittest discover -s tests (render.py / devices.py)
# The Luau CLI resolves require("./x") but not require("./x.luau"), which
# Noctalia needs, so tests run on a temp copy with the extension stripped.
set -euo pipefail
if [ -z "${NW_TEST_ENV:-}" ]; then
  export NW_TEST_ENV=1
  PY="$(nix build --no-link --print-out-paths --impure --expr \
    '(builtins.getFlake "nixpkgs").legacyPackages.${builtins.currentSystem}.python3.withPackages (p: [p.pillow])')"
  export NW_PY="$PY"
  exec nix shell nixpkgs#luau -c bash "$0" "$@"
fi
export PATH="$NW_PY/bin:$PATH"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
cp -r "$ROOT/." "$TMP/"
fail=0

while IFS= read -r -d '' f; do
  luau-compile --null "$f" >/dev/null || { echo "COMPILE FAIL: ${f#$ROOT/}"; fail=1; }
done < <(find "$ROOT" -name '*.luau' -not -path '*/tests/*' -print0)

find "$TMP" -name '*.luau' -exec sed -i -E 's/require\("([^"]+)\.luau"\)/require("\1")/g' {} +
# Luau CLI has no io/json: turn each fixtures/<name>.json into a module
# tests/fixture_<name>.luau returning the decoded value as a Luau table.
for j in "$TMP"/tests/fixtures/*.json; do
  [ -e "$j" ] || continue
  python3 -I - "$j" "$TMP/tests/fixture_$(basename "$j" .json).luau" <<'PY'
import json, sys
def lua(v):
    if isinstance(v, bool): return "true" if v else "false"
    if v is None: return "nil"
    if isinstance(v, (int, float)): return repr(v)
    if isinstance(v, str): return json.dumps(v)
    if isinstance(v, list): return "{" + ",".join(lua(x) for x in v) + "}"
    return "{" + ",".join("[" + json.dumps(k) + "]=" + lua(x) for k, x in v.items()) + "}"
try:
    data = json.load(open(sys.argv[1]))
except ValueError:
    sys.exit(0)  # line-delimited busctl output: Python tests only
open(sys.argv[2], "w").write("return " + lua(data) + "\n")
PY
done
n=0
for t in "$TMP"/tests/*_test.luau; do
  [ -e "$t" ] || continue
  n=$((n+1))
  (cd "$TMP/tests" && luau "$(basename "$t")") || { echo "LUAU FAIL: tests/$(basename "$t")"; fail=1; }
done
echo "luau test files: $n"

(cd "$TMP/tests" && python3 -I -m unittest discover -s . -p "test_*.py" 2>&1) || { rc=$?; [ "$rc" -eq 5 ] || fail=1; }
[ "$fail" -eq 0 ] && echo "ALL PASS" || { echo "FAILURES"; exit 1; }
