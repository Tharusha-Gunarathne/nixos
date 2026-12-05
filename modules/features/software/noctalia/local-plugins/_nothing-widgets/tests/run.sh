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
n=0
for t in "$TMP"/tests/*_test.luau; do
  [ -e "$t" ] || continue
  n=$((n+1))
  (cd "$TMP/tests" && luau "$(basename "$t")") || { echo "LUAU FAIL: tests/$(basename "$t")"; fail=1; }
done
echo "luau test files: $n"

(cd "$TMP/tests" && python3 -I -m unittest discover -s . -p "test_*.py" 2>&1) || { rc=$?; [ "$rc" -eq 5 ] || fail=1; }
[ "$fail" -eq 0 ] && echo "ALL PASS" || { echo "FAILURES"; exit 1; }
