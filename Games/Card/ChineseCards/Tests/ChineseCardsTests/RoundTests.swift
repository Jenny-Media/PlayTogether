import CardKit
import XCTest
@testable import ChineseCards

final class RoundTests: XCTestCase {
    func testPlaySaveAndRematchEveryTableSize() throws {
        let samples = Int(ProcessInfo.processInfo.environment["CARD_DEAL_SAMPLES"] ?? "1") ?? 1
        for sample in 0..<samples { try play(sample: sample) }
    }

    private func play(sample: Int) throws {
        for kind in Variant.allCases {
            for n in kind.seats {
                for rules in kind.rulesets {
                    try play(kind, seats: n, rules: rules, sample: sample)
                }
            }
        }
    }

    private func play(_ kind: Variant, seats n: Int, rules: CardRuleset, sample: Int) throws {
        var game = try Deal(kind, seats: n, seed: UInt64(n + 10 * sample), rules: rules)
        for hand in 1...2 {
            XCTAssertEqual(game.table.number, hand)
            XCTAssertEqual(game.table.rules, rules)
            var steps = 0
            while !game.table.finished {
                steps += 1
                guard steps < 600 else { return XCTFail("Stuck \(kind) \(n)") }
                let seat = game.table.turn
                let view = game.view(for: seat)
                XCTAssertEqual(view.table.rules, rules)
                if steps == 5 {
                    let data = try JSONEncoder().encode(game)
                    XCTAssertEqual(try JSONDecoder().decode(Deal.self, from: data), game)
                }
                let move = try XCTUnwrap(view.suggestion())
                guard view.accepts(move) else { return XCTFail("\(kind) \(view) \(move)") }
                XCTAssertThrowsError(try game.apply(move, by: (seat + 1) % n))
                try game.apply(move, by: seat)
            }
            XCTAssertEqual(game.table.scores.reduce(0, +), 0)
            XCTAssertEqual(game.table.changes.count, n)
            XCTAssertEqual(try JSONDecoder().decode(Deal.self, from: JSONEncoder().encode(game)), game)
            game = try game.nextRound()
        }
    }

    func testTakeoverResultSurvivesReloadAndNextRoundInEveryGame() throws {
        for kind in Variant.allCases {
            let seats = kind.seats.lowerBound
            var game = try Deal(kind, seats: seats, seed: 23)
            for round in 1...2 {
                while !game.table.finished {
                    let seat = game.table.turn
                    let move = try XCTUnwrap(game.view(for: seat).suggestion())
                    try game.apply(move, by: seat)
                    if round == 2 && game.table.number == 2 && game.table.step == 1 {
                        game.startNewSeries()
                        XCTAssertEqual(game.table.scores, Array(repeating: 0, count: seats))
                        XCTAssertEqual(game.table.number, 1)
                    }
                }
                let data = try JSONEncoder().encode(game)
                let restored = try JSONDecoder().decode(Deal.self, from: data)
                XCTAssertEqual(restored, game)
                let next = try restored.nextRound()
                XCTAssertEqual(next.table.number, 2, kind.rawValue)
                XCTAssertEqual(next.table.scores, game.table.changes, kind.rawValue)
                XCTAssertEqual(next.table.levels, game.table.levels, kind.rawValue)
                if round == 2 {
                    game.startNewSeries() // Departure after the result resets only the next hand.
                    XCTAssertEqual(try game.nextRound().table.scores, Array(repeating: 0, count: seats))
                }
                game = next
            }
        }
    }
}
