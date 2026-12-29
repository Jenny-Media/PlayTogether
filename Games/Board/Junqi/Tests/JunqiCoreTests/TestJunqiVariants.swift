import Foundation
import XCTest
@testable import BoardKit
@testable import JunqiCore

final class JunqiVariantTests: XCTestCase {
    private func revealed(_ line: [(Int, Int, JunqiRank)]) throws -> JunqiGame {
        let board = JunqiBoard(variant: .flip)
        let homes = board.home(for: 0) + board.home(for: 1)
        var deck = JunqiGame.flipArmy
        for (p, seat, rank) in line {
            let i = try XCTUnwrap(homes.firstIndex(of: p))
            let j = try XCTUnwrap(deck.firstIndex(of: JunqiPiece(owner: seat, rank: rank)))
            deck.swapAt(i, j)
        }
        var g = JunqiGame(variant: .flip, startingSeat: 0, deck: deck)
        for (p, _, _) in line { XCTAssertTrue(g.play(.flip(p), by: try XCTUnwrap(g.turn))) }
        return g
    }

    func testFlipMediumIgnoresLockedNeighborAndBlocksTheRealFlagAttack() throws {
        for seat in 0...1 {
            func p(_ i: Int) -> Int { seat == 0 ? i : 59 - i }
            let enemy = 1 - seat
            var cards: [(Int, Int, JunqiRank)] = [
                (p(0), seat, .platoon), (p(1), enemy, .platoon), (p(3), enemy, .flag),
                (p(6), seat, .flag), (p(7), enemy, .regiment), (p(8), enemy, .commander),
                (p(12), seat, .company)
            ]
            if seat == 1 { cards.append((20, enemy, .mine)) }
            var game = try revealed(cards)
            XCTAssertTrue(game.play(.move(from: p(7), to: p(13)), by: enemy))
            let capture = JunqiMove.move(from: p(8), to: p(6))
            var trap = game
            XCTAssertTrue(trap.play(.move(from: p(0), to: p(1)), by: seat))
            XCTAssertTrue(trap.play(capture, by: enemy))
            XCTAssertEqual(trap.result, .win(enemy))

            let defense = try XCTUnwrap(game.computerMove(difficulty: .medium))
            XCTAssertEqual(defense, .move(from: p(12), to: p(7)))
            XCTAssertTrue(game.play(defense, by: seat))
            XCTAssertFalse(game.play(capture, by: enemy))
        }
    }

    func testFlipMediumDoesNotTradeWithALockedPieceJustForBeingNextToTheFlag() throws {
        // The unrevealed card at 7 blocks the commander's rail. The platoon
        // at 1 cannot leave headquarters, so neither piece threatens 6.
        let game = try revealed([(0, 0, .platoon), (1, 1, .platoon), (6, 0, .flag), (8, 1, .commander)])
        let choice = try XCTUnwrap(game.computerMove(difficulty: .medium))
        XCTAssertNotEqual(choice, .move(from: 0, to: 1))
    }

    func testFlipMediumPrefersAQuietBlockToAnUnrelatedCaptureOrReveal() throws {
        var game = try revealed([(6, 0, .flag), (7, 1, .engineer), (8, 1, .commander),
                                 (12, 0, .company), (3, 1, .flag), (50, 0, .brigade), (55, 1, .platoon)])
        XCTAssertTrue(game.play(.move(from: 7, to: 13), by: 1))
        // Taking the distant platoon leaves the railway open to the commander.
        var trap = game
        XCTAssertTrue(trap.play(.move(from: 50, to: 55), by: 0))
        XCTAssertTrue(trap.play(.move(from: 8, to: 6), by: 1))
        XCTAssertEqual(trap.result, .win(1))
        XCTAssertEqual(game.computerMove(difficulty: .medium), .move(from: 12, to: 7))
    }

    func testProtectFlagBeforeScoringMoreExpensiveCapture() throws {
        let g = try revealed([(0, 0, .flag), (5, 1, .commander), (10, 0, .bomb), (15, 1, .army)])
        var loss = g
        XCTAssertTrue(loss.play(.move(from: 10, to: 15), by: 0))
        XCTAssertTrue(loss.play(.move(from: 5, to: 0), by: 1))
        XCTAssertEqual(loss.result, .win(1))
        XCTAssertEqual(g.computerMove(difficulty: .hard), .move(from: 10, to: 5))
        XCTAssertEqual(g.computerMove(difficulty: .ultimate), .move(from: 10, to: 5))
    }

    func testFlipMediumAndHardWinImmediatelyEvenWithAnAttackOnTheirOwnFlag() throws {
        var game = try revealed([(0, 0, .flag), (5, 1, .commander), (10, 0, .bomb), (15, 1, .flag)])
        XCTAssertEqual(game.computerMove(difficulty: .medium), .move(from: 10, to: 15))
        let move = try XCTUnwrap(game.computerMove(difficulty: .hard))
        XCTAssertTrue(game.play(move, by: 0))
        XCTAssertEqual(game.result, .win(0))
    }

    func testFlipUltimateRejectsCampAttackThatOpensRailToOwnFlag() throws {
        var g = try revealed([(5, 0, .flag), (6, 0, .commander), (7, 1, .army), (12, 1, .flag)])
        // 6→11 would protect the attacker and threaten 12, but clearing
        // the railway lets the opposing army capture 5 first.
        var trap = g
        XCTAssertTrue(trap.play(.move(from: 6, to: 11), by: 0))
        XCTAssertTrue(trap.play(.move(from: 7, to: 5), by: 1))
        XCTAssertEqual(trap.result, .win(1))

        let move = try XCTUnwrap(g.computerMove(difficulty: .ultimate))
        XCTAssertTrue(g.play(move, by: 0))
        XCTAssertFalse(g.play(.move(from: 7, to: 5), by: 1))
    }

    func testFlipUltimateCounterattacksWhenNoMoveCanSaveTheFlag() throws {
        var g = try revealed([(0, 0, .flag), (5, 1, .commander), (52, 0, .army), (49, 1, .flag)])
        let move = try XCTUnwrap(g.computerMove(difficulty: .ultimate))
        XCTAssertEqual(move, .move(from: 52, to: 48))
        XCTAssertTrue(g.play(move, by: 0))
        XCTAssertTrue(g.play(.flip(2), by: 1))
        XCTAssertTrue(g.play(.move(from: 48, to: 49), by: 0))
        XCTAssertEqual(g.result, .win(0))
    }

    func testFlipUltimateSeesDiagonalCampAttackOutsideTheReplyShortlist() throws {
        let game = try flipPosition("""
        1mine 1regiment 1engineer 1company 1flag 1brigade 1platoon 1army 0battalion 1engineer
        0company 0platoon 1mine 1division 0engineer 1platoon 1regiment 0division 1mine 1engineer
        1brigade 1company 0commander 0army 1battalion 1company 1division 0company 0regiment 0engineer
        0regiment 0company 0flag 0bomb 0brigade 1battalion 0mine 1commander 0bomb 0mine
        1platoon 0brigade 1bomb 0battalion 1bomb 0division 0platoon 0engineer 0platoon 0mine
        """, moves: [[7],[59],[53],[41],[35],[54],[52],[18],[45],[47],[6],[40],[14],[50]])
        // After 6→11 the winning reply 14→13 ranked tenth. A counterattack
        // on the other flag can win before the protected piece can take ours.
        try checkCampDefense(game, losing: .move(from: 6, to: 11), attacker: 14, camp: 13, flag: 7, replies: 54)
    }

    func testFlipUltimateAvoidsVacatingTheOnlyCampBlockingAnAttack() throws {
        // Paired Flip benchmark, deal 42665, seat 1 after 107 plies.
        let game = try flipPosition("""
        0bomb 0company 0flag 1battalion 1mine 1engineer 0engineer 1mine 0brigade 1platoon
        0mine 0division 1mine 1army 0brigade 1flag 1brigade 1company 1bomb 0bomb
        1engineer 1division 1battalion 1commander 0division 1regiment 0mine 1division 1bomb 0battalion
        0engineer 0commander 0army 1engineer 0mine 0platoon 0battalion 0company 1regiment 0platoon
        0platoon 0regiment 1brigade 1platoon 1company 0company 1company 0engineer 1platoon 0regiment
        """, moves: [
            [0],[2],[5],[3],[55],[7],[6],[6,11],[7,13],[10],[56],[11,17],[14],[22],[9],[22,21],
            [8],[20],[4],[17,23],[10,11],[27],[8,7],[24],[7,2],[29],[1],[25],[9,7],[21,27],[25,21],[30],
            [50],[30,36],[55,50],[31],[11,17],[35],[12],[32],[16],[32,38],[7,11],[33],[2,7],[39],[7,9],[37],
            [9,4],[37,42],[12,7],[43],[44],[42,48],[59],[36,42],[21,27],[34],[16,21],[53],[27,32],[28],[32,36],[26],
            [29,28],[49],[34,24],[15],[15,20],[18],[20,35],[19],[24,19],[54],[19,29],[47],[47,46],[52],[14,24],[41],
            [29,26],[38,39],[24,39],[33,38],[4,9],[31,30],[9,34],[30,35],[26,28],[40],[39,44],[45],[34,44],
            [38,44],[41,40],[23,24],[18,23],[24,5],[0,5],[35,5],[7,2],[40,25],[53,54],[58],[54,53],[25,28],[2,7]
        ])
        try checkCampDefense(game, losing: .move(from: 42, to: 38), attacker: 36, camp: 42, flag: 43, replies: 27)
    }

    private func flipPosition(_ cards: String, moves: [[Int]]) throws -> JunqiSimulator {
        let deck = cards.split(whereSeparator: { $0.isWhitespace }).map {
            JunqiPiece(owner: Int($0.prefix(1)), rank: JunqiRank(rawValue: String($0.dropFirst())))
        }
        var game = try XCTUnwrap(JunqiSimulator(variant: .flip, startingSeat: 0, deck: deck))
        for m in moves {
            let move = m.count == 1 ? JunqiMove.flip(m[0]) : .move(from: m[0], to: m[1])
            XCTAssertTrue(game.play(move, by: try XCTUnwrap(game.turn)))
        }
        return game
    }

    private func checkCampDefense(_ game: JunqiSimulator, losing: JunqiMove, attacker: Int,
                                  camp: Int, flag: Int, replies: Int) throws {
        let seat = try XCTUnwrap(game.turn), enemy = 1 - seat
        var trap = game
        XCTAssertTrue(trap.play(losing, by: seat))
        XCTAssertTrue(trap.play(.move(from: attacker, to: camp), by: enemy))
        XCTAssertEqual(trap.legalPlays.count, replies)
        for move in trap.legalPlays {
            var branch = trap
            XCTAssertTrue(branch.play(move, by: seat))
            XCTAssertTrue(branch.play(.move(from: camp, to: flag), by: enemy))
            XCTAssertEqual(branch.result, .win(enemy))
        }

        // Accept any defense that survives, including a faster counterattack.
        let view = game.view(for: seat)
        var answers = [try XCTUnwrap(view.computerMove(difficulty: .ultimate))]
        for heat in [ProcessInfo.ThermalState.serious, .critical] {
            var search = JunqiTactics(view: view, budget: PracticeBudget(thermalState: heat, lowPower: false))
            let move = try XCTUnwrap(search.choose(for: seat))
            if !answers.contains(move) { answers.append(move) }
        }
        for answer in answers {
            try checkReplies(to: answer, in: game)
        }
    }

    private func checkReplies(to answer: JunqiMove, in game: JunqiSimulator) throws {
        let seat = try XCTUnwrap(game.turn), enemy = 1 - seat
        var defended = game
        XCTAssertTrue(defended.play(answer, by: seat))
        for attack in defended.legalPlays {
            var position = defended
            XCTAssertTrue(position.play(attack, by: enemy))
            if let result = position.result {
                XCTAssertNotEqual(result, .win(enemy), "\(answer) permits \(attack)")
                continue
            }
            let survives = position.legalPlays.contains { reply in
                var next = position
                guard next.play(reply, by: seat) else { return false }
                if let won = next.result { return won != .win(enemy) }
                return !next.legalPlays.contains { last in
                    var end = next
                    return end.play(last, by: enemy) && end.result == .win(enemy)
                }
            }
            XCTAssertTrue(survives, "\(answer) permits \(attack)")
        }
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
