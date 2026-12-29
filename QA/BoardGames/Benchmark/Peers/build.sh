#!/bin/bash
# Compile both sets of players without changing the working tree.
set -euo pipefail
if [[ $# -lt 1 || $# -gt 2 ]]; then
    echo 'Usage: bash build.sh EMPTY_DIRECTORY [candidate-revision]' >&2
    exit 2
fi
mkdir -p "$1"
out=$(cd "$1" && pwd)
if [[ -n "$(ls -A "$out")" ]]; then
    echo "Build directory must be empty" >&2
    exit 2
fi
cd "$(git rev-parse --show-toplevel)"
qa=QA/BoardGames/Benchmark
kit=Packages/BoardKit/Sources/BoardKit
baseline=856d9e710e008ec492e3e0e715209a98d715095d
candidate=$(git rev-parse --verify --end-of-options "${2:-HEAD}^{commit}")
flags=(-O -whole-module-optimization -swift-version 6 -module-cache-path "$out/cache" -I "$out")
objects=()
module() {
    local name=$1
    shift
    swiftc "${flags[@]}" -parse-as-library -module-name "$name" -emit-module -emit-object \
        -emit-module-path "$out/$name.swiftmodule" "$@" -o "$out/$name.o"
    objects+=("$out/$name.o")
}
for side in baseline candidate; do
    revision=$baseline
    prefix=Frozen
    if [[ "$side" == candidate ]]; then
        revision=$candidate
        prefix=
    fi
    echo "$side $revision" | tee -a "$out/revisions.txt"
    mkdir "$out/$side"
    git archive "$revision" "$kit/BoardDifficulty.swift" "$kit/PracticeBudget.swift" "$kit/StarBoard.swift" \
        Games/Board/{Gomoku,Star,Junqi}/Sources | tar -x -C "$out/$side"
    if [[ "$side" == baseline ]]; then
        module BoardKit "$out/$side/$kit/"*.swift
    else
        for f in BoardDifficulty.swift PracticeBudget.swift StarBoard.swift; do
            cmp "$out/baseline/$kit/$f" "$out/candidate/$kit/$f"
        done
    fi
    for game in Gomoku Star Junqi; do
        module "$prefix${game}Core" "$out/$side/Games/Board/$game/Sources/${game}Core/"*.swift
    done
done
swiftc "${flags[@]}" -D PRACTICE_PEERS "${objects[@]}" \
    "$qa/Sources/BoardBenchmark/"{Stats,Openings}.swift "$qa/Peers/main.swift" -o "$out/peers"
