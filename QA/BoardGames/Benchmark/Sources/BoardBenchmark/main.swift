import Foundation

struct Failure: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) { self.description = description }
}

struct Options {
    static let help = """
    BoardBenchmark [--games chess,xiangqi,gomoku,go9,star2,flip | all]
                   [--pairs 128] [--skip 0] [--match medium|hard] [--output NEW_FOLDER] [--check]
    Modes: \(Mode.allCases.map(\.rawValue).joined(separator: ", "))
    Each opening is played from both seats. --match selects the higher level.
    --check requires at least 32 pairs and a lower bootstrap bound above 50% in each matchup.
    """
    var games = Mode.standard
    var matchups = Matchup.allCases
    var pairs = 128
    var skip = 0
    var output: URL?
    var check = false

    init(_ arguments: [String]) throws {
        var args = arguments.makeIterator()
        while let flag = args.next() {
            if flag == "--check" { check = true; continue }
            guard let value = args.next(), !value.hasPrefix("--") else { throw Failure("Missing value for \(flag)") }
            switch flag {
            case "--games":
                games = try value == "all" ? Mode.allCases : value.components(separatedBy: ",").map {
                    guard let mode = Mode(rawValue: $0) else { throw Failure("Unknown game \($0)") }
                    return mode
                }
                guard Set(games).count == games.count else { throw Failure("Duplicate game") }
            case "--match":
                guard let match = Matchup(rawValue: value) else { throw Failure("Invalid matchup") }
                matchups = [match]
            case "--pairs":
                guard let n = Int(value), (1...5000).contains(n) else { throw Failure("Invalid pair count") }
                pairs = n
            case "--skip":
                guard let n = Int(value), (0...5000).contains(n) else { throw Failure("Invalid skip count") }
                skip = n
            case "--output":
                output = URL(fileURLWithPath: value, isDirectory: true)
            default: throw Failure("Unknown option \(flag)")
            }
        }
        if check && pairs < 32 { throw Failure("Use at least 32 pairs with --check") }
    }
}

func run(_ options: Options) throws -> Bool {
    var log: FileHandle?
    if let output = options.output {
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: false)
        let url = output.appendingPathComponent("replays.jsonl")
        try Data().write(to: url, options: .withoutOverwriting)
        log = try FileHandle(forWritingTo: url)
    }
    var scores: [Stats] = []
    print("\(options.pairs) openings per matchup, skipping \(options.skip). W/D/L for higher level, score [95%], p95 higher/lower.")
    for mode in options.games {
        for stats in try mode.run(options, log: log) {
            print(stats.line)
            scores.append(stats)
        }
    }
    try log?.close()
    if let output = options.output {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
        try encoder.encode(scores).write(to: output.appendingPathComponent("scores.json"), options: .atomic)
    }
    return !options.check || scores.allSatisfy { $0.lower95 > 0.5 }
}

do {
    let args = Array(CommandLine.arguments.dropFirst())
    if args == ["--help"] { print(Options.help); exit(0) }
    if try !run(Options(args)) { print("Progression check failed."); exit(1) }
} catch {
    FileHandle.standardError.write(Data("BoardBenchmark: \(error)\n\(Options.help)\n".utf8))
    exit(2)
}
