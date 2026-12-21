#!/usr/bin/env bash
# check.sh - parse-check every Lua source with LuaJIT 2.1 (matches Allods runtime).
#
# Usage:
#   scripts/check.sh                  - check all Scripts/*.lua
#   scripts/check.sh path/to/file.lua - check specific file(s)
#
# Wire as a pre-commit hook with:
#   ln -s ../../scripts/check.sh .git/hooks/pre-commit

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$REPO_ROOT"

if ! command -v luajit >/dev/null; then
    echo "error: luajit not installed (pacman -S luajit / apt install luajit)" >&2
    exit 1
fi

if [[ $# -gt 0 ]]; then
    files=("$@")
else
    mapfile -t files < <(find src/ModernUI/Scripts -name '*.lua' -type f | sort)
fi

fail=0
total=${#files[@]}
for f in "${files[@]}"; do
    # `luajit -bl FILE` produces a bytecode listing, but more importantly
    # parses + compiles the file. Any syntax error hits stderr and returns nonzero.
    if ! listing=$(luajit -bl "$f" 2>&1); then
        printf '  \033[31mFAIL\033[0m  %s\n' "$f"
        echo "$listing" | sed 's/^/        /'
        fail=$((fail + 1))
    elif [[ $f == *src/ModernUI/Scripts/* ]] && grep -Eq '(GGET|TGETS|KSTR).*; "x?pcall"$' <<<"$listing"; then
        echo "E.1: forbidden protected call in $f"
        fail=$((fail + 1))
    fi
done

ok=$((total - fail))
echo
if [[ $fail -eq 0 ]]; then
    printf '  \033[32mOK\033[0m  %d files parsed cleanly\n' "$ok"
else
    printf '  \033[31m%d / %d files failed\033[0m\n' "$fail" "$total"
    exit 1
fi
