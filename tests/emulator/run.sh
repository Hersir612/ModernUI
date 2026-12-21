#!/usr/bin/env bash
# AOUIEditor-qt frame tests. All paths are relative to the repository root.
set -euo pipefail
export QT_QPA_PLATFORM="${QT_QPA_PLATFORM:-offscreen}"
root=$(cd "$(dirname "$0")/../.." && pwd)
cd "$root"
suite=tests/emulator
out=$suite/reports
mkdir -p "$out"
: >"$out/failures.log"

if [[ -z ${AOUIEDITOR:-} ]]; then
    for candidate in ../AOUIEditor-qt/{build-rel,build}/aouieditor aouieditor; do
        if [[ $("$candidate" --version 2>/dev/null || true) == 0.47.0 ]]; then
            AOUIEDITOR=$candidate
            break
        fi
    done
fi
if [[ -z ${AOUIEDITOR:-} || $("$AOUIEDITOR" --version) != 0.47.0 ]]; then
    echo "Set AOUIEDITOR to the AOUIEditor-qt 0.47.0 executable" >&2
    exit 2
fi
if [[ -z ${SAMPLE_COMMON:-} ]]; then
    for candidate in ../allods-samples-*/SampleCommon ../allods-samples/SampleCommon ../SampleCommon; do
        if [[ -d $candidate ]]; then SAMPLE_COMMON=$candidate; break; fi
    done
fi
if [[ ! -d ${SAMPLE_COMMON:-} ]]; then
    echo "Set SAMPLE_COMMON to the SampleCommon directory" >&2
    exit 2
fi
command -v jq >/dev/null
status=0
run_case() {
    local name=$1 fixture=$2 test=$3 ticks=$4 screen=$5
    shift 5
    local report="$out/$name.json"
    if [[ -f $out/$name.png ]]; then unlink "$out/$name.png"; fi
    if "$AOUIEDITOR" --emulate src/ModernUI --common "$SAMPLE_COMMON" --screen "$screen" \
        --fixture "$suite/$fixture.json" --test "$suite/$test.lua" --ticks "$ticks" \
        --check-frames --failure-screenshot "$out/$name.png" --json "$@" \
        >"$report" 2>"$out/$name.stderr" &&
        jq -e '.test.passed and .exitCode == 0 and .scriptsMissing == 0 and
            ([.policyErrors[]?, .loadErrors[], .handlerErrors[], .layout.issues[]] | length == 0)' "$report" >/dev/null; then
        echo "PASS $name"
    else
        status=1
        {
            echo "FAIL $name"
            cat "$out/$name.stderr"
            jq -c '.test.loadError // empty, (.test.stages[]? | select(.status != "passed")),
                .layout.issues[]?, .policyErrors[]?, .loadErrors[]?, .handlerErrors[]?' "$report" || true
        } | tee -a "$out/failures.log" >&2
    fi
}

run_case mana druid mana 80 1920x1080 --scenario "$suite/mana.json"
run_case plates plates plates 82 1920x1080 --scenario "$suite/targets.json"
# The editor supplies its class mechanics for each avatar class.
for class in MAGE PSIONIC WARRIOR PRIEST WARLOCK NECROMANCER STALKER PALADIN BARD ENGINEER; do
    jq -n --arg class "$class" '{avatar:{name:$class,player:true,className:$class}}' >"$out/world-$class.json"
    run_case "${class,,}" "reports/world-$class" classes 40 1280x720
done
for roster in party raid; do run_case "$roster" "$roster" group 36 1280x720; done
run_case recovery druid recovery 34 1280x720 --config-in "$suite/recovery.json"
run_case install druid install 38 1280x720 --modal AceGUIFrame_ElvUI
for screen in 1280x720 1280x1024 1920x1080 2560x1440 3440x1440; do
    saved="$out/config-$screen.json"
    classic="$out/classic-$screen.json"
    : >"$saved"
    : >"$classic"
    run_case "layout-$screen" druid layout 40 "$screen" --config-out "$saved"
    if [[ -s $saved ]]; then
        run_case "relogin-$screen" druid relogin 35 "$screen" --config-in "$saved" --relogin 40 --config-out "$classic"
        if [[ -s $classic ]]; then
            run_case "classic-relogin-$screen" druid relogin 35 "$screen" --config-in "$classic" --relogin 40
        else
            echo "Missing $classic" | tee -a "$out/failures.log" >&2
            status=1
        fi
    else
        echo "Missing $saved" | tee -a "$out/failures.log" >&2
        status=1
    fi
done
exit "$status"
