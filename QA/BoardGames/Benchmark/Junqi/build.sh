#!/bin/bash
# Build a macOS-only driver, with the reviewed opponents in a separate module.
set -euo pipefail
root=$(git rev-parse --show-toplevel)
cd "$root"
lab=QA/BoardGames/Benchmark/Junqi
out=${1:?Supply an empty build directory outside the checkout}
binary=junqi
prototype=false
duel=false
rev=8ff41cc3fb5d0d4713c120da1189fbeeab0d63e0
if [[ $# == 2 && ( $2 == --team-match || $2 == --duel-match ) ]]; then
    binary=team-match
    if [[ $2 == --duel-match ]]; then
        binary=duel-match
        duel=true
    fi
    prototype=true
    rev=229a151d79b3ec268d788bdfb314c7d77577d7bc
elif [[ $# != 1 ]]; then
    echo "Usage: build.sh empty-directory [--team-match|--duel-match]" >&2
    exit 1
fi
mkdir -p "$out"
out=$(cd "$out" && pwd)
if [[ -n "$(ls -A "$out")" ]]; then
    echo "Build directory must be empty" >&2
    exit 1
fi
kit=Packages/BoardKit/Sources/BoardKit
core=Games/Board/Junqi/Sources/JunqiCore
git archive "$rev" "$core" "$kit/BoardDifficulty.swift" "$kit/PracticeBudget.swift" | tar -x -C "$out"
if [[ $prototype == true ]]; then
    for source in BoardDifficulty.swift PracticeBudget.swift; do
        cmp "$kit/$source" "$out/$kit/$source"
    done
fi
cat > "$out/MatchBuild.swift" <<EOF
enum MatchBuild {
    static var prototype: Bool { $prototype }
    static let duel = $duel
    static let reference = "$rev"
}
EOF
flags=(-O -whole-module-optimization -module-cache-path "$out/cache" -I "$out")
module() {
    local name=$1
    shift
    swiftc "${flags[@]}" -parse-as-library -emit-module -emit-object -module-name "$name" \
        -emit-module-path "$out/$name.swiftmodule" "$@" -o "$out/$name.o"
}
module BoardKit -enable-testing "$kit/BoardDifficulty.swift" "$kit/PracticeBudget.swift"
module FrozenJunqi "$out/$core"/*.swift
swiftc "${flags[@]}" "$out/BoardKit.o" "$out/FrozenJunqi.o" "$core"/*.swift "$lab"/*.swift \
    "$out/MatchBuild.swift" -o "$out/$binary"
cp "$lab/positions.json" "$lab/practice.json" "$lab/variants.json" "$lab/team-endgames.json" "$out/"
