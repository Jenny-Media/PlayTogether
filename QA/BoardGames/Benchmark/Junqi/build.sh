#!/bin/bash
# Build a macOS-only driver, with the reviewed opponents in a separate module.
set -euo pipefail
root=$(git rev-parse --show-toplevel)
cd "$root"
lab=QA/BoardGames/Benchmark/Junqi
out=${1:?Supply an empty build directory outside the checkout}
mkdir -p "$out"
out=$(cd "$out" && pwd)
if [[ -n "$(ls -A "$out")" ]]; then
    echo "Build directory must be empty" >&2
    exit 1
fi
rev=8ff41cc3fb5d0d4713c120da1189fbeeab0d63e0
kit=Packages/BoardKit/Sources/BoardKit
core=Games/Board/Junqi/Sources/JunqiCore
git archive "$rev" "$core" | tar -x -C "$out"
flags=(-O -whole-module-optimization -module-cache-path "$out/cache" -I "$out")
module() {
    local name=$1
    shift
    swiftc "${flags[@]}" -parse-as-library -emit-module -emit-object -module-name "$name" \
        -emit-module-path "$out/$name.swiftmodule" "$@" -o "$out/$name.o"
}
module BoardKit -enable-testing "$kit/BoardDifficulty.swift" "$kit/PracticeBudget.swift"
module FrozenJunqi "$out/$core"/*.swift
swiftc "${flags[@]}" "$out/BoardKit.o" "$out/FrozenJunqi.o" "$core"/*.swift "$lab"/*.swift -o "$out/junqi"
cp "$lab/positions.json" "$lab/variants.json" "$out/"
