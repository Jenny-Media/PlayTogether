import Foundation
import XCTest
@testable import BoardKit
@testable import JunqiCore

final class JunqiVariantTests: XCTestCase {
    func testProtectFlagBeforeScoringMoreExpensiveCapture() throws {
        let board = JunqiBoard(variant: .flip)
        let homes = board.home(for: 0) + board.home(for: 1)
        var deck = JunqiGame.flipArmy
        let line: [(Int, Int, JunqiRank)] = [
            (0, 0, .flag), (5, 1, .commander), (10, 0, .bomb), (15, 1, .army)
        ]
        for (p, seat, rank) in line {
            let i = try XCTUnwrap(homes.firstIndex(of: p))
            let j = try XCTUnwrap(deck.firstIndex(of: JunqiPiece(owner: seat, rank: rank)))
            deck.swapAt(i, j)
        }
        var g = JunqiGame(variant: .flip, startingSeat: 0, deck: deck)
        for (p, _, _) in line { XCTAssertTrue(g.play(.flip(p), by: try XCTUnwrap(g.turn))) }
        var loss = g
        XCTAssertTrue(loss.play(.move(from: 10, to: 15), by: 0))
        XCTAssertTrue(loss.play(.move(from: 5, to: 0), by: 1))
        XCTAssertEqual(loss.result, .win(1))
        XCTAssertEqual(g.computerMove(difficulty: .ultimate), .move(from: 10, to: 5))
    }

    func testLastPairIsUnorderedAndUsesOnlyPublicInventory() throws {
        let board = JunqiBoard(variant: .flip)
        let homes = board.home(for: 0) + board.home(for: 1)
        var deck = JunqiGame.flipArmy
        let a = try XCTUnwrap(deck.firstIndex(of: .init(owner: 0, rank: .commander)))
        let b = try XCTUnwrap(deck.firstIndex(of: .init(owner: 1, rank: .engineer)))
        var first = JunqiGame(variant: .flip, startingSeat: 0, deck: deck)
        deck.swapAt(a, b)
        var second = JunqiGame(variant: .flip, startingSeat: 0, deck: deck)
        for i in homes.indices where i != a && i != b {
            let turn = try XCTUnwrap(first.turn)
            XCTAssertTrue(first.play(.flip(homes[i]), by: turn))
            XCTAssertTrue(second.play(.flip(homes[i]), by: turn))
        }
        let view = first.view(for: 0)
        XCTAssertEqual(view, second.view(for: 0))
        let pair = try XCTUnwrap(JunqiFlip(view: view, board: board, budget: PracticeBudget())?.pair)
        XCTAssertEqual(Set(pair.points), [homes[a], homes[b]])
        XCTAssertEqual(Set(pair.cards), [deck[a], deck[b]])
        let choice = try XCTUnwrap(view.computerMove(difficulty: .ultimate))
        XCTAssertEqual(second.computerMove(difficulty: .ultimate), choice)
        XCTAssertTrue(first.play(choice, by: 0))
        XCTAssertTrue(second.play(choice, by: 0))
    }

    func testTeamsRetainActualRanksThroughMaskedContactsAndCommanderDeaths() throws {
        for variant in [JunqiVariant.teamOpen, .teamHidden] {
            let board = JunqiBoard(variant: variant)
            var contacts = 0, disclosures = 0
            for seed in 1...4 {
                var rng = Repeatable(seed: UInt64(seed))
                var game = JunqiGame(variant: variant, startingSeat: seed % 4)
                while game.deploying {
                    let s = try XCTUnwrap(game.turn)
                    XCTAssertTrue(game.play(.deploy(board.deployment(for: s, using: &rng)), by: s))
                }
                while let s = game.turn {
                    let projection = game.view(for: s)
                    let view = try JSONDecoder().decode(JunqiView.self, from: JSONEncoder().encode(projection))
                    let armies = try XCTUnwrap(view.teamArmies())
                    XCTAssertEqual(armies.map(\.options), projection.teamArmies()?.map(\.options))
                    for owner in 0..<4 {
                        let oracle = game.view(for: owner)
                        for p in board.points where oracle.pieces[p]?.owner == owner {
                            let actual = try XCTUnwrap(oracle.pieces[p]?.rank)
                            XCTAssertTrue(armies[owner].options[p].contains(actual))
                            if view.pieces[p]?.rank == .flag && owner % 2 != s % 2 {
                                disclosures += 1
                                for q in board.points where view.pieces[q]?.owner == owner {
                                    XCTAssertFalse(armies[owner].options[q].contains(.commander))
                                }
                            }
                        }
                    }
                    let move = try XCTUnwrap(view.computerMove(difficulty: .expert))
                    if case let .move(_, t) = move, view.pieces[t] != nil { contacts += 1 }
                    XCTAssertTrue(game.play(move, by: s))
                }
            }
            XCTAssertGreaterThan(contacts, 0)
            XCTAssertGreaterThan(disclosures, 0)
        }
    }

    func testCancelledSearchNeverPlaysInTeamOrFlip() async throws {
        for variant in [JunqiVariant.teamHidden, .teamOpen, .flip] {
            var rng = Repeatable()
            var game = JunqiGame(variant: variant, using: &rng)
            let board = JunqiBoard(variant: variant)
            while game.deploying {
                let s = try XCTUnwrap(game.turn)
                XCTAssertTrue(game.play(.deploy(board.deployment(for: s, using: &rng)), by: s))
            }
            let view = game.view(for: game.turn)
            let choice = await Task.detached {
                withUnsafeCurrentTask { $0?.cancel() }
                return view.computerMove(difficulty: .ultimate)
            }.value
            XCTAssertNil(choice)
        }
    }
}
