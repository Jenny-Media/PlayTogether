import Foundation
@_spi(Benchmark) import XiangqiCore

extension XiangqiTrial {
    // Pin the original d570577 Release executable independently of the input
    // folders. Consistency across those folders alone cannot establish its role.
    static let archivedClassicalSHA256 = "7a501208b0de16fab325863679253543c4994007ff571c3624f9914c1c173785"

    private static func controlArguments(_ arguments: [String]) throws -> (String, [String]) {
        guard arguments.first == "--classical-sha256" else {
            return (archivedClassicalSHA256, arguments)
        }
        guard arguments.count >= 2, ExternalReport.validSHA256(arguments[1]) else {
            throw Failure("Expected a lowercase SHA-256 for the frozen classical build")
        }
        return (arguments[1], Array(arguments.dropFirst(2)))
    }

    static func report(_ arguments: [String]) throws -> String {
        let (classicalHash, paths) = try controlArguments(arguments)
        guard !paths.isEmpty, paths.count.isMultiple(of: 2) else { throw Failure(help) }
        let bases = stride(from: 0, to: paths.count, by: 2).map { paths[$0] }
        let controls = try ExternalReport.xiangqiControls(bases, classicalSHA256: classicalHash)
        var candidateHash: String?
        var direct = [Pair](), external = [Pair]()
        var candidateTimes: [UInt64] = [], currentTimes: [UInt64] = []
        for (i, (control, pairs)) in controls.enumerated() {
            let root = URL(fileURLWithPath: paths[i * 2 + 1], isDirectory: true)
            let data = try Data(contentsOf: root.appendingPathComponent("manifest.json"))
            let manifest = try JSONDecoder().decode(Manifest.self, from: data)
            let log = try Data(contentsOf: root.appendingPathComponent("replays.jsonl"))
            guard manifest.skip == control.skip, manifest.pairs == control.pairs,
                  manifest.fairyName == control.name, manifest.fairySHA256 == control.binarySHA256,
                  manifest.networkSHA256 == control.networkSHA256, manifest.nodes == control.nodes,
                  manifest.skill == 20, manifest.threads == 1,
                  ExternalReport.validSHA256(manifest.nativeSHA256), manifest.nativeSHA256 != classicalHash,
                  candidateHash == nil || candidateHash == manifest.nativeSHA256,
                  manifest.replaySHA256 == ExternalOptions.checksum(log)
            else { throw Failure("Mismatched Xiangqi trial or replay digest at \(root.path)") }
            candidateHash = manifest.nativeSHA256
            var records = log.split(separator: 10).makeIterator()
            for pair in pairs {
                var generator = Generator(seed: UInt64(pair.seed))
                let opening = try generator.xiangqi().position
                func read(_ opponent: Opponent, _ side: XiangqiSide) throws -> Result {
                    guard let line = records.next() else { throw Failure("Incomplete Xiangqi trial") }
                    let record = try JSONDecoder().decode(Record.self, from: line)
                    let result = try record.validate(seed: pair.seed, opening: opening, opponent: opponent, side: side)
                    if opponent == .ultimate {
                        candidateTimes += record.candidateNS
                        currentTimes += record.opponentNS
                    }
                    return result
                }
                direct.append(try Pair(seed: pair.seed, higherFirst: read(.ultimate, .red),
                                       higherSecond: read(.ultimate, .black)))
                external.append(try Pair(seed: pair.seed, higherFirst: read(.fairy, .red),
                                         higherSecond: read(.fairy, .black)))
            }
            guard records.next() == nil else { throw Failure("Unexpected Xiangqi trial games") }
        }

        let baseline = controls.flatMap { $0.1 }
        let differences = zip(external, baseline).map { $0.score - $1.score }
        let delta = differences.reduce(0, +) / Double(differences.count)
        let bounds = Stats.interval(differences)
        func summary(_ label: String, _ pairs: [Pair]) -> String {
            let score = ExternalScore(level: .ultimate, pairs: pairs, native: [], engine: [])
            return "\(label) \(score.wins)/\(score.draws)/\(score.losses) " +
                String(format: "%.2f%% [%.2f, %.2f] Red/Black %.2f/%.2f",
                       score.score * 100, score.lower95 * 100, score.upper95 * 100,
                       score.firstScore * 100, score.secondScore * 100)
        }
        return [
            "\(direct.count) openings per match, Fairy at \(controls.first?.0.nodes ?? 0) nodes, W/D/L and score [paired 95% interval]",
            summary("CC0 vs previous", direct),
            summary("Previous vs Fairy", baseline),
            summary("CC0 vs Fairy", external),
            String(format: "Change vs Fairy %+.2f pp [%+.2f, %+.2f]", delta * 100,
                   bounds.0 * 100, bounds.1 * 100),
            String(format: "Direct match p95 CC0/previous %.2f/%.2f ms",
                   Stats.p95(candidateTimes), Stats.p95(currentTimes))
        ].joined(separator: "\n")
    }
}

extension XiangqiTrial.Record {
    func validate(seed expected: Int, opening: XiangqiGame,
                  opponent rival: XiangqiTrial.Opponent, side: XiangqiSide) throws -> Result {
        let plies = final.moves.count - opening.moves.count
        guard seed == expected, initial == opening, opponent == rival, candidate == side,
              final.redSeat == 0, final.turn == nil, final.finish != .resignation, final.finish != .agreedDraw,
              final.moves.starts(with: opening.moves), (1...benchmarkDecisionLimit).contains(plies),
              candidateNS.count == (plies + (opening.turn == side ? 1 : 0)) / 2,
              candidateNS.count + opponentNS.count == plies
        else { throw Failure("Invalid continuation or seat for Xiangqi seed \(expected)") }
        return final.winner.map { $0 == candidate ? .win : .loss } ?? .draw
    }
}

extension XiangqiTrial {
    /// Repeat the first Swift decision in each frozen replay. Both evaluators
    /// see the very same position, alternating which one runs first.
    static func timing(_ arguments: [String]) throws -> String {
        let (classicalHash, paths) = try controlArguments(arguments)
        guard let path = paths.first else { throw Failure(help) }
        try requireModel(ExternalOptions.checksum(URL(fileURLWithPath: path)))
        let directories = Array(paths.dropFirst())
        let controls = try ExternalReport.xiangqiControls(directories, classicalSHA256: classicalHash)
        var current: [UInt64] = [], candidate: [UInt64] = []
        for (directory, batch) in zip(directories, controls) {
            let url = URL(fileURLWithPath: directory).appendingPathComponent("replays.jsonl")
            let bytes = try Data(contentsOf: url)
            guard ExternalOptions.checksum(bytes) == batch.0.replaySHA256 else { throw Failure("Changed control") }
            for line in bytes.split(separator: 10) {
                let replay = try JSONDecoder().decode(ExternalReplay<XiangqiGame>.self, from: line)
                let ply = replay.initial.moves.count + replay.nativeSeat
                guard replay.initial.turn == .red, replay.final.moves.count > ply else {
                    throw Failure("Missing first move for the previous player")
                }
                let game = replay.final.replay(through: ply)
                for useNetwork in (current.count % 4 < 2 ? [false, true] : [true, false]) {
                    let start = DispatchTime.now().uptimeNanoseconds
                    let move = useNetwork ? game.computerMove(difficulty: .ultimate) : game.benchmarkClassicalUltimateMove()
                    let ns = DispatchTime.now().uptimeNanoseconds - start
                    guard let move, game.legalMoves.contains(move) else { throw Failure("Illegal timed move") }
                    if useNetwork { candidate.append(ns) }
                    else {
                        guard move == replay.final.moves[ply] else { throw Failure("Previous move differs from frozen control") }
                        current.append(ns)
                    }
                }
            }
        }
        func line(_ label: String, _ ns: [UInt64]) -> String {
            let median = Double(ns.sorted()[(ns.count - 1) / 2]) / 1e6
            return String(format: "%@ median/p95 %.2f/%.2f ms", label, median, Stats.p95(ns))
        }
        return ["Matched \(current.count) frozen decisions", line("Previous", current), line("CC0", candidate)]
            .joined(separator: "\n")
    }
}
