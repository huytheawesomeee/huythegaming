#!/usr/bin/env bash
# Runs the unit tests headless. Set GODOT to the Godot binary if it is not on PATH.
# Fails on any SCRIPT ERROR too: Godot stops a test at an error but the runner
# cannot see that, so the test would otherwise report PASS.
set -uo pipefail

cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"

# A fresh clone has no imported pictures or music yet, and the scenes need them.
if [ ! -d .godot/imported ]; then
	"$GODOT" --headless --path . --import >/dev/null 2>&1
fi

output=$("$GODOT" --headless --path . -s res://tests/test_runner.gd 2>&1)
status=$?
echo "$output"
if grep -q "SCRIPT ERROR" <<<"$output"; then
	echo "Script errors during tests (see above)."
	exit 1
fi
exit $status
