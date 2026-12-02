#!/usr/bin/env bash
# Runs the UI tests split across several simulators at once.
#
# Usage: scripts/ui-tests.sh [-w workers] [--no-build] [Class | Class/testMethod ...]
#   -w N        simulators to use (default $SB_UI_WORKERS, else 2)
#   --no-build  skip build-for-testing (the products from the last build are used)
#   filters     only these classes or methods, as in -only-testing (default: every UI test)
#
# Why not Xcode's own -parallel-testing-enabled: it clones and boots fresh simulators on every
# run and splits work by class, and NavigationTests is most of the suite, so it measured no faster
# than one simulator. Here the simulators ("Sweatbook UI 1…N") are created once and stay booted,
# and individual tests are balanced across them by their last measured durations
# (kept in $DERIVED/ui-test-timings.json).
#
# Environment: SB_UI_WORKERS, SB_DERIVED_DATA (outside the repo), SB_SIM_DEVICE (device type id).

set -euo pipefail
cd "$(dirname "$0")/.."

WORKERS=${SB_UI_WORKERS:-2}
BUILD=1
FILTERS=()
while [ $# -gt 0 ]; do
    case "$1" in
        -w) WORKERS=$2; shift 2 ;;
        --no-build) BUILD=0; shift ;;
        -h|--help) sed -n '2,15p' "$0"; exit 0 ;;
        *) FILTERS+=("$1"); shift ;;
    esac
done

DERIVED=${SB_DERIVED_DATA:-$HOME/Library/Developer/Xcode/DerivedData/Sweatbook-CLI}
DEVICE_TYPE=${SB_SIM_DEVICE:-com.apple.CoreSimulator.SimDeviceType.iPhone-18-Pro-Max}
TIMINGS="$DERIVED/ui-test-timings.json"
RUN_DIR="$DERIVED/ui-test-runs/$(date +%Y%m%d-%H%M%S)"
mkdir -p "$RUN_DIR"
start=$(date +%s)

# MARK: Simulators

# The newest available iOS runtime, preferring the general one over device-specific builds.
RUNTIME=$(xcrun simctl list runtimes -j | python3 -c '
import json, sys
runtimes = [r for r in json.load(sys.stdin)["runtimes"] if r["isAvailable"] and r["platform"] == "iOS"]
runtimes.sort(key=lambda r: (tuple(int(p) for p in r["version"].split(".")), "-iPhone" not in r["identifier"]))
print(runtimes[-1]["identifier"])')

simulator_id() { # $1 = name
    xcrun simctl list devices -j | python3 -c '
import json, sys
name, runtime = sys.argv[1], sys.argv[2]
devices = json.load(sys.stdin)["devices"].get(runtime, [])
print(next((d["udid"] for d in devices if d["name"] == name and d["isAvailable"]), ""))' "$1" "$RUNTIME"
}

SIMULATORS=()
for i in $(seq 1 "$WORKERS"); do
    name="Sweatbook UI $i"
    udid=$(simulator_id "$name")
    [ -z "$udid" ] && udid=$(xcrun simctl create "$name" "$DEVICE_TYPE" "$RUNTIME")
    SIMULATORS+=("$udid")
    xcrun simctl boot "$udid" 2>/dev/null || true # already booted is fine
done
for udid in "${SIMULATORS[@]}"; do xcrun simctl bootstatus "$udid" -b >/dev/null; done

# MARK: Build

if [ "$BUILD" = 1 ]; then
    echo "Building…"
    xcodebuild build-for-testing -quiet -project Sweatbook.xcodeproj -scheme Sweatbook \
        -destination "platform=iOS Simulator,id=${SIMULATORS[0]}" -derivedDataPath "$DERIVED"
fi

# MARK: Shards

# Test methods come from the sources: asking xcodebuild to enumerate them costs ~20 s.
python3 - "$WORKERS" "$TIMINGS" "$RUN_DIR" "${FILTERS[@]+"${FILTERS[@]}"}" <<'PY'
import json, os, re, sys
from pathlib import Path

workers, timings_path, run_dir, filters = int(sys.argv[1]), sys.argv[2], Path(sys.argv[3]), sys.argv[4:]
tests = {}  # class -> [method]
for source in sorted(Path("SweatbookUITests").glob("*.swift")):
    current = None
    for line in source.read_text().splitlines():
        if m := re.match(r"\s*(?:final\s+)?class\s+(\w+)\s*:\s*XCTestCase", line):
            current = m.group(1); tests.setdefault(current, [])
        elif current and (m := re.match(r"\s*(?:@MainActor\s+)?func\s+(test\w*)\s*\(", line)):
            tests[current].append(m.group(1))

def wanted(cls, method):
    return not filters or any(f in (cls, f"{cls}/{method}") for f in filters)

timings = json.loads(Path(timings_path).read_text()) if os.path.exists(timings_path) else {}
DEFAULT = 4.0  # an unmeasured test
units = []      # (seconds, [ids]) kept together on one simulator
for cls, methods in tests.items():
    ids = [f"{cls}/{m}" for m in methods if wanted(cls, m)]
    if ids:
        units.append((sum(timings.get(i, DEFAULT) for i in ids), ids))

# A class stays on one simulator, so the app it launches is reset rather than relaunched for
# each of its tests; a class bigger than a fair share is split by method to keep shards even.
total = sum(seconds for seconds, _ in units)
share = total / workers if workers else total
split = []
for seconds, ids in units:
    if seconds > share and len(ids) > 1:
        split += [(timings.get(i, DEFAULT), [i]) for i in ids]
    else:
        split.append((seconds, ids))

shards = [[0.0, []] for _ in range(workers)]
for seconds, ids in sorted(split, key=lambda u: -u[0]):  # longest first, onto the lightest shard
    shard = min(shards, key=lambda s: s[0])
    shard[0] += seconds; shard[1] += ids

for n, (seconds, ids) in enumerate(shards, 1):
    (run_dir / f"shard-{n}.txt").write_text("".join(f"{i}\n" for i in sorted(ids)))
    print(f"Simulator {n}: {len(ids)} tests, ~{round(seconds)} s")
PY

# MARK: Run

PIDS=()
for i in $(seq 1 "$WORKERS"); do
    list="$RUN_DIR/shard-$i.txt"
    [ -s "$list" ] || continue
    args=()
    while read -r id; do args+=("-only-testing:SweatbookUITests/$id"); done < "$list"
    xcodebuild test-without-building -quiet -project Sweatbook.xcodeproj -scheme Sweatbook \
        -destination "platform=iOS Simulator,id=${SIMULATORS[$((i - 1))]}" -derivedDataPath "$DERIVED" \
        -parallel-testing-enabled NO -resultBundlePath "$RUN_DIR/shard-$i.xcresult" \
        "${args[@]}" > "$RUN_DIR/shard-$i.log" 2>&1 &
    PIDS+=($!)
done
for pid in "${PIDS[@]}"; do wait "$pid" || true; done

# MARK: Results

python3 - "$TIMINGS" "$RUN_DIR" "$(( $(date +%s) - start ))" <<'PY'
import json, os, subprocess, sys
from pathlib import Path

timings_path, run_dir, wall = sys.argv[1], Path(sys.argv[2]), sys.argv[3]
timings = json.loads(Path(timings_path).read_text()) if os.path.exists(timings_path) else {}
passed = failed = 0
problems = []
ran = set()
for bundle in sorted(run_dir.glob("shard-*.xcresult")):
    def tool(*args):
        out = subprocess.run(["xcrun", "xcresulttool", "get", "test-results", *args, "--path", str(bundle)],
                             capture_output=True, text=True).stdout
        return json.loads(out) if out.strip() else {}
    summary = tool("summary")
    if not summary:
        problems.append(f"{bundle.stem}: no results, see {bundle.with_suffix('.log')}"); continue
    passed += summary.get("passedTests", 0); failed += summary.get("failedTests", 0)
    problems += [f"{f.get('testIdentifierString') or f.get('testName')}: {f['failureText'].splitlines()[0]}" for f in summary.get("testFailures", [])]
    def walk(node, cls=None):
        if node.get("nodeType") == "Test Suite": cls = node["name"]
        if node.get("nodeType") == "Test Case" and node.get("durationInSeconds") is not None:
            test_id = f"{cls}/{node['name'].rstrip('()')}"
            timings[test_id] = round(node["durationInSeconds"], 1)
            ran.add(test_id)
        for child in node.get("children", []): walk(child, cls)
    for node in tool("tests").get("testNodes", []): walk(node)
for bundle in sorted(run_dir.glob("shard-*.txt")):
    if not bundle.with_suffix(".xcresult").exists():
        problems.append(f"{bundle.stem}: no result bundle, see {bundle.with_suffix('.log')}")
    # A test that was assigned but never reported (a runner that died, a bad filter) is a failure.
    problems += [f"{test_id}: never ran" for test_id in bundle.read_text().split() if test_id not in ran]

Path(timings_path).write_text(json.dumps(timings, indent=1, sort_keys=True))
print(f"\n{passed} passed, {failed} failed in {wall} s · results in {run_dir}")
for problem in problems: print("  ✘", problem)
sys.exit(1 if failed or problems else 0)
PY
