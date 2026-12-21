#!/usr/bin/env bash
# Headless regression suite: stubs the Allods engine, loads the vendored Ace
# libs + the swapped ModernUI modules, exercises the migration surface; then the
# perf budgets (tests/perf: engine/widget calls per scenario).
set -u
cd "$(dirname "$0")/.." || exit 2
status=0
luajit tests/harness.lua || status=1
tests/perf/run.sh || status=1
exit $status
