import BoardKit
import Foundation

enum Matchup: String, CaseIterable, Codable {
    case medium, hard, expert, ultimate

    var higher: BoardDifficulty {
        switch self {
        case .medium: .medium
        case .hard: .hard
        case .expert: .expert
        case .ultimate: .ultimate
        }
    }

    var lower: BoardDifficulty {
        switch self {
        case .medium: .easy
        case .hard: .medium
        case .expert: .hard
        case .ultimate: .expert
        }
    }
}

enum Result: String, Codable {
    case win, draw, loss, other
    var points: Double {
        switch self {
        case .win: 1
        case .loss: 0
        case .draw, .other: 0.5
        }
    }
}

struct Pair: Codable {
    let seed: Int
    let higherFirst: Result
    let higherSecond: Result

    var score: Double { (higherFirst.points + higherSecond.points) / 2 }
}

struct Stats: Codable {
    let game: Mode
    let matchup: Matchup
    let pairs: [Pair]
    let wins, draws, losses, otherWins: Int
    let score, firstScore, secondScore: Double
    let lower95, upper95: Double
    let seatDifference, seatDifferenceLower95, seatDifferenceUpper95: Double
    let higherMedianMS, higherP95ms, higherMaxMS, lowerP95ms: Double
    let decisions: Int

    init(game: Mode, matchup: Matchup, pairs: [Pair], times: [BoardDifficulty: [UInt64]]) {
        self.game = game
        self.matchup = matchup
        self.pairs = pairs
        let results = pairs.flatMap { [$0.higherFirst, $0.higherSecond] }
        wins = results.filter { $0 == .win }.count
        draws = results.filter { $0 == .draw }.count
        losses = results.filter { $0 == .loss }.count
        otherWins = results.filter { $0 == .other }.count
        firstScore = pairs.map(\.higherFirst.points).reduce(0, +) / Double(pairs.count)
        secondScore = pairs.map(\.higherSecond.points).reduce(0, +) / Double(pairs.count)
        // Divide once to preserve exact inclusive target boundaries.
        score = (Double(wins) + 0.5 * Double(draws + otherWins)) / Double(results.count)
        (lower95, upper95) = Self.interval(pairs.map(\.score))
        // Resample the within-opening difference as well as the mean.
        // Positive differences favor the first seat (Black in Go).
        seatDifference = firstScore - secondScore
        (seatDifferenceLower95, seatDifferenceUpper95) = Self.interval(
            pairs.map { $0.higherFirst.points - $0.higherSecond.points }
        )
        decisions = times.values.reduce(0) { $0 + $1.count }
        let higher = (times[matchup.higher] ?? []).sorted()
        higherMedianMS = higher.isEmpty ? 0 : Double(higher[(higher.count - 1) / 2]) / 1_000_000
        higherP95ms = higher.isEmpty ? 0 : Double(higher[(higher.count * 95 - 1) / 100]) / 1_000_000
        higherMaxMS = Double(higher.last ?? 0) / 1_000_000
        lowerP95ms = Self.p95(times[matchup.lower] ?? [])
    }

    static func p95(_ nanos: [UInt64]) -> Double {
        guard !nanos.isEmpty else { return 0 }
        return Double(nanos.sorted()[(nanos.count * 95 - 1) / 100]) / 1_000_000
    }

    /// Resample whole openings. The two results from a single opening are correlated.
    static func interval(_ scores: [Double]) -> (Double, Double) {
        var rng = Generator(seed: 0x20261227)
        let count = UInt64(scores.count)
        var samples: [Double] = []
        for _ in 0..<5000 {
            var sum = 0.0
            for _ in scores { sum += scores[Int(rng.next() % count)] }
            samples.append(sum / Double(count))
        }
        samples.sort()
        return (samples[124], samples[4874])
    }

    var line: String {
        let record = "\(wins)/\(draws)/\(losses)" + (otherWins == 0 ? "" : " +\(otherWins) other")
        let gap = game.isGo ? String(format: "  Black minus White %+.1f pp [%+.1f, %+.1f]",
                                        100 * seatDifference, 100 * seatDifferenceLower95,
                                        100 * seatDifferenceUpper95) : ""
        return "\(game.rawValue) \(matchup.higher.rawValue) vs \(matchup.lower.rawValue)  \(record)  "
            + String(format: "%.1f%% [%.1f, %.1f]  by seat %.1f/%.1f  p95 %.2f/%.2f ms",
                     100 * score, 100 * lower95, 100 * upper95, 100 * firstScore, 100 * secondScore,
                     higherP95ms, lowerP95ms) + gap
    }
}
