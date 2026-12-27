import CardKit
import XCTest
@testable import BigTwoCore

final class BigTwoRulesTests: XCTestCase {
    private func cards(_ labels: String) -> [PlayingCard] {
        labels.split(separator: " ").map { label in
            PlayingCard.standardDeck.first { $0.label == String(label) }!
        }
    }

    private func play(_ labels: String) throws -> BigTwoPlay {
        try XCTUnwrap(BigTwoPlay(cards(labels), by: 1))
    }

    func testBigTwoOrderAndSuitTies() throws {
        XCTAssertEqual(BigTwoRules.sorted(cards("2♠ A♥ 3♣ 3♠ 2♥ 3♥ K♥ 3♦")), cards("3♦ 3♣ 3♥ 3♠ K♥ A♥ 2♥ 2♠"))
        XCTAssertTrue(try play("2♦").beats(play("A♠")))
        XCTAssertTrue(try play("3♣ 3♠").beats(play("3♦ 3♥")))
        XCTAssertTrue(try play("4♥ 4♣ 4♦").beats(play("3♠ 3♣ 3♥")))
        XCTAssertFalse(try play("4♥ 4♣").beats(play("3♣")))
        XCTAssertFalse(try play("2♥ 2♦").beats(play("2♦ 2♥")))
        XCTAssertEqual(BigTwoRules.kind(of: cards("9♦ 9♣ 9♥")), .triple)
    }

    func testFiveCardHierarchy() throws {
        let hands = try [
            play("7♣ 6♦ 4♣ 5♠ 3♥"),
            play("A♣ 10♠ Q♠ J♦ K♥"),
            play("A♥ 10♦ Q♥ J♥ K♠"),
            play("3♣ 5♣ 7♣ 9♣ J♣"),
            play("3♦ 6♦ 7♦ 9♦ J♦"),
            play("3♥ 6♥ 7♥ 9♥ J♥"),
            play("3♠ 4♠ 6♠ 8♠ 2♠"),
            play("3♣ 3♦ 3♠ 2♥ 2♠"),
            play("6♠ 6♣ 9♠ 9♦ 9♥"),
            play("3♥ 3♠ 3♣ 3♦ 10♥"),
            play("A♥ A♠ A♣ A♦ 4♣"),
            play("3♦ 4♦ 5♦ 6♦ 7♦"),
            play("10♠ J♠ Q♠ K♠ A♠"),
        ]
        XCTAssertEqual(hands.map(\.kind), [
            .straight, .straight, .straight, .flush, .flush, .flush, .flush,
            .fullHouse, .fullHouse, .fourOfAKind, .fourOfAKind, .straightFlush, .straightFlush,
        ])
        for (lower, higher) in zip(hands, hands.dropFirst()) {
            XCTAssertTrue(higher.beats(lower))
            XCTAssertFalse(lower.beats(higher))
        }
    }

    func testInvalidShapesAndTwosInRuns() {
        for invalid in ["", "3♣ 3♣", "3♣ 4♣", "3♣ 3♦ 5♦", "3♣ 3♦ 3♥ 3♠",
                        "3♥ 3♣ 10♦ K♣ K♠", "A♠ 2♣ 3♥ 4♣ 5♣", "J♠ Q♥ K♣ A♥ 2♣",
                        "10♠ J♠ Q♠ K♠ A♠ 2♠"] {
            XCTAssertNil(BigTwoRules.kind(of: cards(invalid)), invalid)
        }
        XCTAssertEqual(BigTwoRules.kind(of: cards("J♠ Q♠ K♠ A♠ 2♠")), .flush)
        XCTAssertNil(BigTwoPlay(cards("3♦"), by: 4))
    }

    func testScoreBandsBalance() {
        XCTAssertEqual(BigTwoRules.scoreChanges(counts: [0, 1, 7, 8]), [24, -1, -7, -16])
        XCTAssertEqual(BigTwoRules.scoreChanges(counts: [12, 13, 0, 13]), [-24, -39, 102, -39])
        XCTAssertEqual(BigTwoRules.scoreChanges(counts: [13, 13, 13, 0]), [-39, -39, -39, 117])
        XCTAssertEqual(BigTwoRules.scoreChanges(counts: [13, 13, 1, 3]), [0, 0, 0, 0])
    }

    func testOptionalLowStraightAndRematch() throws {
        let low = cards("A♠ 2♠ 3♣ 4♠ 5♦")
        XCTAssertNil(BigTwoRules.kind(of: low))
        let wheel = try XCTUnwrap(BigTwoPlay(low, by: 1, lowAce: true))
        XCTAssertEqual(wheel.kind, .straight)
        XCTAssertTrue(try play("3♣ 4♦ 5♥ 6♠ 7♣").beats(wheel))
        let stronger = try XCTUnwrap(BigTwoPlay(cards("A♦ 2♦ 3♣ 4♠ 5♠"), by: 1, lowAce: true))
        XCTAssertTrue(stronger.beats(wheel))
        XCTAssertEqual(BigTwoRules.kind(of: cards("A♣ 2♣ 3♣ 4♣ 5♣"), lowAce: true), .straightFlush)
        XCTAssertNil(BigTwoRules.kind(of: cards("2♣ 3♣ 4♣ 5♥ 6♣"), lowAce: true))
        var game = BigTwoGame(seed: 75, lowAce: true)
        while let seat = game.turn {
            let view = game.view(for: seat)
            XCTAssertTrue(view.lowAce)
            let move = try XCTUnwrap(view.computerMove())
            guard game.play(move, by: seat) && game.moveCount < 250 else { return XCTFail() }
        }
        let data = try JSONEncoder().encode(game)
        let copy = try JSONDecoder().decode(BigTwoGame.self, from: data)
        XCTAssertEqual(game, copy)
        XCTAssertTrue(try XCTUnwrap(copy.nextRound()).lowAce)
        let bad = String(decoding: data, as: UTF8.self).replacingOccurrences(of: "v1-wheel", with: "standard")
        XCTAssertThrowsError(try JSONDecoder().decode(BigTwoGame.self, from: Data(bad.utf8)))
    }
}
