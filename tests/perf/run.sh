#!/usr/bin/env bash
# Engine-facing cost of ModernUI per scenario: engine calls, widget calls,
# event deliveries and the heaviest frame, each held to a budget.
# PERF_VERBOSE=1 adds the per-module and per-API breakdown.
set -u
root="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$root" || exit 2
luajit tests/perf/test_hot_paths.lua --unit-auras || exit 1
luajit tests/perf/test_hot_paths.lua --roster || exit 1
luajit tests/perf/test_hot_paths.lua --combat || exit 1
luajit tests/perf/test_hot_paths.lua
