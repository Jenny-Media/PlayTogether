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
    } else {
        guard args.count == 4, let level = BoardDifficulty(rawValue: args[1]),
              level == .expert || level == .ultimate,
              let seed = Int(args[2]), (1...50000).contains(seed),
              let count = Int(args[3]), (1...(50001 - seed)).contains(count) else {
            throw Problem("Usage: junqi [expert|ultimate firstSeed pairs]")
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        for i in seed..<(seed + count) {
            for seat in 0...1 {
                let match = try Match(seed: i, seat: seat, opponent: level)
                print(String(decoding: try encoder.encode(match), as: UTF8.self))
            }
        }
    }
} catch {
    print(error)
    exit(1)
}
