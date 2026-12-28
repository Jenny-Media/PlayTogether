import BoardKit
import Foundation

struct Problem: Error, CustomStringConvertible {
    let description: String
    init(_ message: String) { description = message }
}

do {
    let args = CommandLine.arguments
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
            throw Problem("Usage: junqi [--team-safety | --team-prototype | expert|ultimate firstSeed pairs [hidden|flip|teamHidden|teamOpen]]")
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        for i in seed..<(seed + count) {
            for seat in 0...1 {
                let match = try Match(seed: i, seat: seat, opponent: level, variant: mode)
                print(String(decoding: try encoder.encode(match), as: UTF8.self))
            }
        }
    }
} catch {
    print(error)
    exit(1)
}
