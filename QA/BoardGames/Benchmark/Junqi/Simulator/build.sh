#!/bin/bash
# Standalone macOS test. Keep the pre-extraction rules outside the app and
# independent of the strength benchmark's older opponents.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
out=${1:?Supply an empty scratch directory}
mkdir -p "$out"
out=$(cd "$out" && pwd)
if [[ -n "$(ls -A "$out")" ]]; then
    echo "Build directory must be empty" >&2
    exit 1
fi
rev=229a151d79b3ec268d788bdfb314c7d77577d7bc
kit=Packages/BoardKit/Sources/BoardKit
core=Games/Board/Junqi/Sources/JunqiCore
lab=QA/BoardGames/Benchmark/Junqi/Simulator
git archive "$rev" "$core" "$kit/BoardDifficulty.swift" "$kit/PracticeBudget.swift" | tar -x -C "$out"
flags=(-O -whole-module-optimization -module-cache-path "$out/cache" -I "$out")
module() {
    local name=$1
    shift
    swiftc "${flags[@]}" -parse-as-library -emit-module -emit-object -module-name "$name" \
        -emit-module-path "$out/$name.swiftmodule" "$@" -o "$out/$name.o"
}
for source in BoardDifficulty.swift PracticeBudget.swift; do
    cmp "$kit/$source" "$out/$kit/$source"
done
module BoardKit "$out/$kit/BoardDifficulty.swift" "$out/$kit/PracticeBudget.swift"
module FrozenJunqi "$out/$core"/*.swift
swiftc "${flags[@]}" "$out/BoardKit.o" "$out/FrozenJunqi.o" "$core"/*.swift "$lab"/*.swift -o "$out/check"
echo "Compiled against $rev"
