import Foundation

struct Failure: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) { self.description = description }
}

struct Options {
    static let help = """
    BoardBenchmark [--games chess,xiangqi,gomoku,go9,star2,flip | all]
                   [--pairs 128] [--skip 0] [--match medium|hard|expert|ultimate] [--output NEW_FOLDER] [--check]
                   [--check-target | --check-progression] [--max-go-gap POINTS]
    BoardBenchmark beginner --help lists the optional learner probes.
    BoardBenchmark xiangqi-cc0 --help lists the Xiangqi evaluator experiment.
    BoardBenchmark external --help lists the optional local reference opponents.
    Modes: \(Mode.allCases.map(\.rawValue).joined(separator: ", "))
    Each opening is played from both seats. --match selects the higher level.
    --match ultimate selects Ultimate vs Expert in the selected games.
    --check requires at least 32 pairs and a lower bootstrap bound above 50% in each matchup.
    --check-target requires at least 32 pairs and a score of 60–75% through Expert or at least 75% for Ultimate.
    --check-progression checks the selected modes with at least 32 pairs, 70–85% for Medium and Ultimate,
    and 65–80% for Hard and Expert. Use --games all to include all variants.
    --max-go-gap sets an absolute Black/White difference limit in percentage points.
    """
    var games = Mode.standard
    var matchups = Matchup.allCases
    var pairs = 128
    var skip = 0
    var output: URL?
    var check = false
    var checkTarget = false
    var checkProgression = false
    var maxGoGap: Int?

    func accepts(_ stats: Stats) -> Bool {
        let target = stats.matchup == .ultimate ? 0.75...1.0 : 0.60...0.75
        if checkTarget && !target.contains(stats.score) { return false }
        if checkProgression {
            let outer = stats.matchup == .medium || stats.matchup == .ultimate
            let band = outer ? 0.70...0.85 : 0.65...0.80
            if !band.contains(stats.score) { return false }
        }
        if check && stats.lower95 <= 0.5 { return false }
        if stats.game.isGo, let maxGoGap {
            // Compare half-points to keep an exact boundary inclusive.
            let difference = stats.pairs.reduce(0.0) { $0 + ($1.higherFirst.points - $1.higherSecond.points) }
            return abs(difference) * 100 <= Double(maxGoGap * stats.pairs.count)
        }
        return true
    }

    init(_ arguments: [String]) throws {
        var args = arguments.makeIterator()
        while let flag = args.next() {
            if flag == "--check-target" { checkTarget = true; continue }
            if flag == "--check-progression" { checkProgression = true; continue }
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
                guard let n = Int(value), (0...45_000).contains(n) else { throw Failure("Invalid skip count") }
                skip = n
            case "--max-go-gap":
                guard let gap = Int(value), (0...100).contains(gap) else { throw Failure("Invalid Go gap") }
                maxGoGap = gap
            case "--output":
                output = URL(fileURLWithPath: value, isDirectory: true)
            default: throw Failure("Unknown option \(flag)")
            }
        }
        if maxGoGap != nil && !games.contains(where: { $0.isGo }) { throw Failure("Select a Go mode") }
        if checkProgression && checkTarget { throw Failure("Choose one target scheme") }
        if (check || checkTarget || checkProgression || maxGoGap != nil) && pairs < 32 {
            throw Failure("Use at least 32 pairs for checks")
        }
    }
}

func run(_ options: Options) throws -> Bool {
    if options.games.contains(.xiangqi), options.matchups.contains(.ultimate) { try NativeXiangqiModel.require() }
    if options.games.contains(where: { $0.isGo }) {
        try NativeGoModel.require()
    }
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
    return scores.allSatisfy(options.accepts)
}

let args = Array(CommandLine.arguments.dropFirst())
do {
    if args.first == "xiangqi-cc0" {
        if args.dropFirst() == ["--help"] { print(XiangqiTrial.help); exit(0) }
        if args.dropFirst().first == "report" {
            print(try XiangqiTrial.report(Array(args.dropFirst(2))))
        } else if args.dropFirst().first == "timing" {
            print(try XiangqiTrial.timing(Array(args.dropFirst(2))))
        } else {
            try XiangqiTrial(Array(args.dropFirst())).run()
        }
        exit(0)
    }
    if args.first == "beginner" {
        if args.dropFirst() == ["--help"] { print(BeginnerTrial.help); exit(0) }
        try BeginnerTrial(Array(args.dropFirst())).run()
        exit(0)
    }
    if args.first == "external" {
        if args.dropFirst() == ["--help"] { print(ExternalOptions.help); exit(0) }
        let command = args.dropFirst().first
        let legacy = args.dropFirst(2).first == "--allow-legacy"
        let directories = Array(args.dropFirst(legacy ? 3 : 2))
        if command == "report" {
            print(try ExternalReport.csv(directories, allowLegacy: legacy))
        } else if command == "check-go" {
            let result = try ExternalReport.checkGo(directories, allowLegacy: legacy)
            print(result.summary)
            if !result.passed { exit(1) }
        } else {
            try ExternalOptions(Array(args.dropFirst())).run()
        }
        exit(0)
    }
    if args == ["--help"] { print(Options.help); exit(0) }
    if try !run(Options(args)) { print("Benchmark check failed."); exit(1) }
} catch {
    let help = args.first == "xiangqi-cc0" ? XiangqiTrial.help
        : args.first == "beginner" ? BeginnerTrial.help : args.first == "external" ? ExternalOptions.help : Options.help
    FileHandle.standardError.write(Data("BoardBenchmark: \(error)\n\(help)\n".utf8))
    exit(2)
}
