import BoardKit
import Foundation

struct Problem: Error, CustomStringConvertible {
    let description: String
    init(_ message: String) { description = message }
}

do {
    let usage = MatchBuild.prototype
        ? "Usage: team-match --team-match expert|ultimate firstSeed pairs"
        : "Usage: junqi [--team-safety | --team-prototype | expert|ultimate firstSeed pairs [hidden|flip|teamHidden|teamOpen]]"
    var args = CommandLine.arguments
    if MatchBuild.prototype {
        guard args.count == 5, args[1] == "--team-match" else {
            throw Problem(usage)
        }
        args.remove(at: 1)
        args.append("teamHidden")
    }
    if args.count == 1 {
        try tactics()
        try teamSafety()
        try variantTactics()
    } else if args.count == 2 && args[1] == "--team-prototype" {
        try teamPrototype()
    } else if args.count == 2 && args[1] == "--team-safety" {
        try teamSafety()
    } else {
        guard (4...5).contains(args.count),
              let mode = JunqiVariant(rawValue: args.count == 5 ? args[4] : "hidden"), mode != .open,
              let level = BoardDifficulty(rawValue: args[1]),
              level == .expert || level == .ultimate,
              let seed = Int(args[2]), (1...50000).contains(seed),
              let count = Int(args[3]), (1...(50001 - seed)).contains(count) else {
            throw Problem(usage)
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        for i in seed..<(seed + count) {
            for seat in 0...1 {
                let match = try Match(seed: i, seat: seat, opponent: level, variant: mode)
                var data = try encoder.encode(match)
                data.append(10)
                try FileHandle.standardOutput.write(contentsOf: data)
            }
        }
    }
} catch {
    print(error)
    exit(1)
}
