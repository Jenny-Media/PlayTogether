import BoardKit
import CryptoKit
import Foundation

enum ReferenceEngine: String, Codable {
    case fairy, stockfish, rapfi, katago

    var budgetRange: ClosedRange<Int> { self == .katago ? 1...100_000 : 1...10_000_000 }

    /// Match the identity announced by UCI, GTP or Gomocup, both when
    /// connecting and when reading a saved run. Version strings may vary.
    func accepts(name: String) -> Bool {
        let prefix: String = switch self {
        case .stockfish: "Stockfish "
        case .fairy: "Fairy-Stockfish "
        case .katago: "KataGo "
        case .rapfi: #"name="Rapfi", version="#
        }
        return name.hasPrefix(prefix) && !name.contains(where: \.isNewline)
            && name.dropFirst(prefix.count).contains { !$0.isWhitespace }
    }

    func accepts(skill: Double?) -> Bool {
        switch self {
        case .stockfish, .fairy:
            guard let skill, (0...20).contains(skill) else { return false }
            return self == .fairy || skill.rounded() == skill
        case .rapfi, .katago:
            return skill == nil
        }
    }

    func supports(_ mode: Mode) -> Bool {
        switch self {
        case .fairy: mode == .chess || mode == .xiangqi
        case .stockfish: mode == .chess
        case .rapfi: mode == .gomoku
        case .katago: mode.isGo
        }
    }
}

struct ExternalOptions {
    static let pairRange = 1...5000
    static let skipRange = 0...45_000

    static let help = """
    BoardBenchmark external --engine ENGINE --binary PATH --game GAME
                            [--level all|easy|medium|hard|expert|ultimate] [--pairs 32] [--skip 0] [--output NEW_FOLDER]
    fairy       chess or xiangqi  [--nodes 1000] [--skill 20] [--network PATH]
    stockfish   chess             [--nodes 1000] [--skill 20] (bundled evaluation)
    rapfi       gomoku            [--nodes 1000] (internal configuration)
    katago      go9, go13 or go19 [--visits 4] --network PATH
    BoardBenchmark external report [--allow-legacy] RUN_FOLDER [RUN_FOLDER ...] checks replays and prints CSV.
    BoardBenchmark external check-go [--allow-legacy] RUN_FOLDER [RUN_FOLDER ...] checks one size against two-visit KataGo.
    --allow-legacy permits one historical folder without native or replay hashes. It cannot be pooled.
    Use trusted local executables. See External.md for supported network checksums.
    """
    let engine: ReferenceEngine
    let game: Mode
    let levels: [BoardDifficulty]
    let binary: URL
    let output, network: URL?
    let pairs, skip, budget: Int
    let skill: Double?

    init(_ arguments: [String]) throws {
        var args = arguments.makeIterator()
        var options = [String: String]()
        while let flag = args.next() {
            guard flag.hasPrefix("--"), let value = args.next(), !value.isEmpty, !value.hasPrefix("--"),
                  !value.contains(where: \.isNewline), options[flag] == nil else {
                throw Failure("Duplicate or invalid argument \(flag)")
            }
            options[flag] = value
        }
        func take(_ name: String) -> String? { options.removeValue(forKey: "--" + name) }
        func number(_ name: String, _ initial: Int, _ range: ClosedRange<Int>) throws -> Int {
            guard let value = Int(take(name) ?? String(initial)), range.contains(value) else {
                throw Failure("Invalid --\(name)")
            }
            return value
        }
        guard let reference = ReferenceEngine(rawValue: take("engine") ?? ""),
              let mode = Mode(rawValue: take("game") ?? ""), reference.supports(mode),
              let path = take("binary") else { throw Failure("Select a supported engine, game and binary") }
        engine = reference
        game = mode
        binary = URL(fileURLWithPath: path).standardizedFileURL
        output = take("output").map { URL(fileURLWithPath: $0, isDirectory: true) }
        let level = take("level") ?? "all"
        if level == "all" { levels = BoardDifficulty.allCases }
        else if let selected = BoardDifficulty(rawValue: level) { levels = [selected] }
        else { throw Failure("Invalid level") }
        pairs = try number("pairs", 32, Self.pairRange)
        skip = try number("skip", 0, Self.skipRange)
        budget = try reference == .katago ? number("visits", 4, reference.budgetRange)
            : number("nodes", 1000, reference.budgetRange)
        if reference == .fairy || reference == .stockfish {
            guard let value = Double(take("skill") ?? "20"), reference.accepts(skill: value)
            else { throw Failure("Invalid UCI skill") }
            skill = value
        } else { skill = nil }
        if reference == .fairy || reference == .katago {
            network = take("network").map { URL(fileURLWithPath: $0).standardizedFileURL }
            if reference == .katago && network == nil { throw Failure("KataGo requires --network") }
        } else { network = nil }
        if let flag = options.keys.sorted().first { throw Failure("Unsupported option \(flag)") }
    }

    static func checksum(_ file: URL) throws -> String {
        try checksum(Data(contentsOf: file, options: .mappedIfSafe))
    }

    static func checksum(_ bytes: Data) -> String {
        SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
    }

    static let goNetworkHash = "f5d32604e3675c480c7c8f6aa579a1ea857135628a0afccc8fa56330fbacd38d"

    static func networkHash(for game: Mode) -> String? {
        switch game {
        case .chess: "3475407dc19973ea44467678634cce023d620e419770c111cc8937fe6689ec87"
        case .xiangqi: "c07e94a5c7cbeae443ed79a8fa412875d833a7f8e04333815e39729c59d52e11"
        case .go9, .go13, .go19: goNetworkHash
        default: nil
        }
    }

    func verifiedNetwork() throws -> String? {
        guard let network else { return nil }
        let hash = try Self.checksum(network)
        guard hash == Self.networkHash(for: game) else { throw Failure("Unrecognized \(game.rawValue) network SHA-256 \(hash)") }
        return hash
    }
}
