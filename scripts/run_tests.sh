#!/usr/bin/env bash
# Runs the unit tests headless. Set GODOT to the Godot binary if it is not on PATH.
set -euo pipefail

cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"

exec "$GODOT" --headless --path . -s res://tests/test_runner.gd
