import BoardKit
import Foundation

struct Problem: Error, CustomStringConvertible {
    let description: String
    init(_ message: String) { description = message }
}

do {
    let usage: String
    var args = CommandLine.arguments
    if MatchBuild.duel {
        usage = "Usage: duel-match --duel-match expert|ultimate firstSeed pairs open|hidden|flip"
        guard args.count == 6, args[1] == "--duel-match", ["open", "hidden", "flip"].contains(args[5]) else { throw Problem(usage) }
        args.remove(at: 1)
    } else if MatchBuild.prototype {
        usage = "Usage: team-match --team-match expert|ultimate firstSeed pairs [teamHidden|teamOpen]"
        guard (5...6).contains(args.count), args[1] == "--team-match",
              args.count == 5 || JunqiVariant(rawValue: args[5])?.seatCount == 4 else {
            throw Problem(usage)
        }
        args.remove(at: 1)
        if args.count == 4 { args.append("teamHidden") }
    } else {
        usage = "Usage: junqi [--team-safety | --team-prototype [teamHidden|teamOpen] | --duel-prototype open|hidden|flip"
            + " | expert|ultimate firstSeed pairs [hidden|flip|teamHidden|teamOpen]]"
    }
    if args.count == 1 {
        try tactics()
        try teamSafety()
        try variantTactics()
    } else if args.count == 3 && args[1] == "--duel-prototype" && args[2] == "open" {
        try openPrototype()
    } else if args.count == 3 && args[1] == "--duel-prototype" && args[2] == "hidden" {
        try hiddenPrototype()
    } else if args.count == 3 && args[1] == "--duel-prototype" && args[2] == "flip" {
        try flipPrototype()
    } else if (2...3).contains(args.count) && args[1] == "--team-prototype" {
        guard let variant = JunqiVariant(rawValue: args.count == 3 ? args[2] : "teamHidden"),
              variant.seatCount == 4 else { throw Problem(usage) }
        try teamPrototype(variant)
    } else if args.count == 2 && args[1] == "--team-safety" {
        try teamSafety()
    } else {
        guard (4...5).contains(args.count),
              let mode = JunqiVariant(rawValue: args.count == 5 ? args[4] : "hidden"), mode != .open || MatchBuild.duel,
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
