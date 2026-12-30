import Foundation
@_spi(Benchmark) import XiangqiCore

/// Separate from the strength ladder. Candidate scores must never be pooled
/// with scores from the app's Ultimate, even when the openings match.
struct XiangqiTrial {
    static let help = """
    BoardBenchmark xiangqi-cc0 --binary FAIRY --network XIANGQI_NNUE --output NEW_FOLDER
                               [--pairs 32] [--skip 0] [--nodes 1000|40000]
    BoardBenchmark xiangqi-cc0 report [--classical-sha256 HASH] BASE TRIAL [BASE TRIAL ...]
    BoardBenchmark xiangqi-cc0 timing [--classical-sha256 HASH] XIANGQI_NNUE BASE [BASE ...]
    The default control is the archived classical build from d570577.
    For a local rebuild, supply its SHA-256 independently of the result folders.
    CC0 Ultimate plays previous Ultimate and Fairy-Stockfish NNUE (skill 20, default 1000 nodes).
    """

    enum Opponent: String, Codable, CaseIterable { case ultimate, fairy }
    struct Record: Codable {
        let seed: Int
        let opponent: Opponent
        let candidate: XiangqiSide
        let initial, final: XiangqiGame
        let candidateNS, opponentNS: [UInt64]
    }
    struct Manifest: Codable {
        let skip, pairs: Int
        let fairyName, fairySHA256, networkSHA256, nativeSHA256, replaySHA256: String
        let nodes, threads, skill: Int
    }

    let options: ExternalOptions
    let output, weights: URL

    init(_ arguments: [String]) throws {
        options = try ExternalOptions(["--engine", "fairy", "--game", "xiangqi", "--level", "ultimate",
                                       "--skill", "20"] + arguments)
        guard let output = options.output, let weights = options.network,
              [1000, 40_000].contains(options.budget) else { throw Failure(Self.help) }
        self.output = output
        self.weights = weights
    }

    static func requireModel(_ hash: String) throws {
        guard hash == ExternalOptions.networkHash(for: .xiangqi) else { throw Failure("Expected the pinned CC0 file") }
        try NativeXiangqiModel.require()
    }

    func run() throws {
        let data = try Data(contentsOf: weights)
        let networkHash = ExternalOptions.checksum(data)
        try Self.requireModel(networkHash)
        guard let executable = Bundle.main.executableURL else { throw Failure("Missing benchmark executable") }
        let nativeHash = try ExternalOptions.checksum(executable)
        let fairyHash = try ExternalOptions.checksum(options.binary)
        let starts = try Mode.xiangqi.openings(pairs: options.pairs, skip: options.skip) { try $0.xiangqi() }
        let engine = try ReferencePlayer(options)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: false)
        let log = output.appendingPathComponent("replays.jsonl")
        try Data().write(to: log, options: .withoutOverwriting)
        let file = try FileHandle(forWritingTo: log)
        for (seed, initial) in starts {
            for opponent in Opponent.allCases {
                for candidate in [XiangqiSide.red, .black] {
                    if opponent == .fairy { try engine.newGame() }
                    var ours: [UInt64] = [], theirs: [UInt64] = []
                    let context = "CC0 vs \(opponent), \(seed), \(candidate)"
                    let end = try playGame(initial, context: context, turn: \.turn,
                                           play: { $0.play($1, by: $2) }) { game, side in
                        let start = DispatchTime.now().uptimeNanoseconds
                        if side == candidate {
                            let move = game.computerMove(difficulty: .ultimate)
                            ours.append(DispatchTime.now().uptimeNanoseconds - start)
                            return move
                        }
                        let move = opponent == .ultimate ? game.benchmarkClassicalUltimateMove()
                            : try engine.choose(history: game.moves, legal: game.legalMoves)
                        theirs.append(DispatchTime.now().uptimeNanoseconds - start)
                        return move
                    }
                    let record = Record(seed: seed, opponent: opponent, candidate: candidate,
                                        initial: initial, final: end, candidateNS: ours, opponentNS: theirs)
                    var line = try encoder.encode(record)
                    line.append(10)
                    try file.write(contentsOf: line)
                    print("\(context) · \(end.outcome) · \(end.moves.count) plies")
                }
            }
        }
        try file.close()
        try engine.finish()
        guard try ExternalOptions.checksum(executable) == nativeHash,
              try ExternalOptions.checksum(options.binary) == fairyHash,
              try ExternalOptions.checksum(weights) == networkHash else { throw Failure("Inputs changed during run") }
        let manifest = try Manifest(skip: options.skip, pairs: options.pairs, fairyName: engine.name,
                                    fairySHA256: fairyHash, networkSHA256: networkHash, nativeSHA256: nativeHash,
                                    replaySHA256: ExternalOptions.checksum(log), nodes: options.budget,
                                    threads: 1, skill: 20)
        try encoder.encode(manifest).write(to: output.appendingPathComponent("manifest.json"), options: .withoutOverwriting)
    }
}
