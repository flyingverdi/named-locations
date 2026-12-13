#!/usr/bin/env bash
# Runs the mod against a stubbed Hyperspace/Multiverse API. No FTL needed.
#
# There is no Lua interpreter on this box, so the suite runs under lupa (Lua
# embedded in Python) inside a local venv, created on first run.
#
#   ./test.sh          full suite (should end "ALL PASS")
#   ./test.sh tally    name-type distribution over 4000 beacons
#   ./test.sh diag     scratch script for one-off debugging
set -euo pipefail

DEV="$(cd "$(dirname "$0")" && pwd)"
cd "$DEV"

if [ ! -d venv ]; then
    echo "creating venv..."
    python3 -m venv venv
    ./venv/bin/pip install --quiet lupa
fi

script="${1:-harness}.lua"
[ -f "$script" ] || { echo "no such script: $script" >&2; exit 1; }

# Test against what the text files say now, not a stale names.lua.
python3 gen_names.py
if [ -d ../MV/data ]; then
    python3 gen_environments.py
    python3 gen_crew_joins.py
fi
# Separate commands, not an && chain: under set -e a failure early in a chain
# doesn't stop the script, and the Lua suite would still end "ALL PASS".
if [ "$script" = harness.lua ]; then
    python3 test_gen_names.py
    python3 test_gen_crew_joins.py
fi

./venv/bin/python -c "
from lupa import LuaRuntime
LuaRuntime(unpack_returned_tuples=True).execute(open('$script').read())"
