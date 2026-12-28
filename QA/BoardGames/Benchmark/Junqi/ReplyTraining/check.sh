#!/bin/bash
# Build the development fitter outside the repository with the app's
# feature implementation. No training code or replays are in JunqiCore.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
out=${1:?Supply an empty directory outside the checkout}
mkdir -p "$out"
if [[ -n "$(ls -A "$out")" ]]; then
    echo "Build directory must be empty" >&2
    exit 1
fi
kit=Packages/BoardKit/Sources/BoardKit
core=Games/Board/Junqi/Sources/JunqiCore
lab=QA/BoardGames/Benchmark/Junqi/ReplyTraining
flags=(-O -whole-module-optimization -module-cache-path "$out/cache" -I "$out")
swiftc "${flags[@]}" -parse-as-library -emit-module -emit-object -module-name BoardKit \
    -emit-module-path "$out/BoardKit.swiftmodule" "$kit/BoardDifficulty.swift" \
    "$kit/PracticeBudget.swift" -o "$out/BoardKit.o"
swiftc "${flags[@]}" "$out/BoardKit.o" "$core"/*.swift "$lab/main.swift" -o "$out/fit"
"$out/fit" < "$lab/games.jsonl"
