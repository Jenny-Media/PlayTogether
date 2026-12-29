import JunqiCore
import XCTest
@testable import BoardBenchmark

final class TeamHardTests: XCTestCase {
    // Replay recorded moves so changes to earlier AI choices cannot hide the threat.
    private func checkDefense(seed: UInt64, moves: [(Int, Int)], mistake: JunqiMove,
                              capture: JunqiMove) throws {
        for variant in [JunqiVariant.teamHidden, .teamOpen] {
            var rng = Generator(seed: seed)
            var game = try rng.junqi(variant).position
            for (from, to) in moves {
                let seat = try XCTUnwrap(game.turn)
                guard game.play(.move(from: from, to: to), by: seat) else {
                    return XCTFail("Invalid replay at ply \(game.moveCount) in \(variant)")
                }
            }

            let seat = try XCTUnwrap(game.turn)
            let next = (seat + 1) % 4
            func winningReplies(to move: JunqiMove) -> [JunqiMove] {
                var after = game
                guard after.play(move, by: seat), after.turn == next else {
                    XCTFail("Expected a legal move and a reply in \(variant)")
                    return []
                }
                let opponent = after.view(for: next)
                var wins = [JunqiMove]()
                for from in opponent.board.points {
                    for to in opponent.targets(from: from) {
                        var end = after
                        let reply = JunqiMove.move(from: from, to: to)
                        XCTAssertTrue(end.play(reply, by: next))
                        // Immobilization can credit the opponent's partner.
                        if case let .win(winner) = end.result, winner % 2 == next % 2 {
                            wins.append(reply)
                        }
                    }
                }
                return wins
            }

            XCTAssertEqual(winningReplies(to: mistake), [capture], variant.rawValue)
            let defense = try XCTUnwrap(game.view(for: seat).computerMove(difficulty: .hard))
            XCTAssertEqual(winningReplies(to: defense), [], "\(variant) chose \(defense)")
        }
    }

    func testHardTradesAgainstAnAttackerKnownToOutrankAPlatoon() throws {
        // The attacker beat a company on 168. A bomb can still remove it.
        try checkDefense(seed: 311, moves: [
            (264, 247), (154, 155), (26, 43), (147, 108), (197, 147), (175, 197), (76, 75), (151, 133),
            (147, 131), (197, 213), (42, 41), (150, 149), (131, 132), (213, 230), (93, 110), (149, 131),
            (246, 229), (140, 123), (110, 112), (133, 132), (229, 211), (158, 175), (60, 77), (108, 93),
            (263, 245), (107, 108), (43, 60), (93, 76), (280, 263), (106, 107), (112, 113), (76, 59),
            (263, 246), (123, 106), (113, 114), (59, 43), (246, 229), (122, 123), (95, 112), (43, 26),
            (229, 213), (108, 91), (27, 26), (131, 113), (213, 197), (107, 112), (75, 91), (132, 131),
            (197, 146), (112, 78), (41, 59), (113, 108), (146, 147), (106, 107), (58, 75), (131, 113),
            (147, 131), (123, 106), (75, 93), (113, 110), (131, 132), (175, 176), (61, 112), (115, 113),
            (132, 133), (138, 121), (44, 95), (108, 91), (133, 134), (107, 108), (60, 61), (110, 93),
            (134, 135), (108, 91), (59, 75), (148, 131), (195, 144), (106, 108), (61, 78), (131, 114),
            (194, 147), (124, 107), (91, 108), (113, 112), (147, 165), (105, 106), (95, 147), (130, 113),
            (165, 166), (104, 105), (147, 165), (113, 110), (211, 194), (103, 104), (75, 91), (110, 93),
            (228, 211), (102, 103), (78, 146), (93, 75), (245, 228), (121, 122), (146, 147), (75, 58),
            (144, 142), (122, 123), (147, 164), (58, 41), (142, 147), (123, 124), (108, 142), (41, 24),
            (147, 148), (107, 108), (142, 147), (114, 110), (148, 149), (106, 107), (147, 148), (116, 112),
            (149, 167), (105, 106), (148, 149), (112, 27), (167, 168), (104, 105), (149, 167)
        ], mistake: .move(from: 185, to: 168), capture: .move(from: 168, to: 169))
    }

    func testHardStopsAnEngineerBeforeAttackingADecoyHeadquarters() throws {
        // Public moves identify the engineer on 26 and rule out the flag on 135.
        try checkDefense(seed: 426, moves: [
            (212, 211), (175, 176), (42, 41), (132, 131), (263, 245), (120, 121), (26, 43), (113, 108),
            (246, 229), (138, 139), (60, 77), (131, 113), (229, 213), (139, 123), (43, 60), (113, 110),
            (280, 263), (158, 175), (25, 43), (110, 93), (263, 247), (176, 193), (95, 112), (93, 75),
            (211, 193), (175, 93), (77, 95), (114, 112), (193, 142), (93, 77), (41, 59), (112, 95),
            (142, 141), (77, 60), (59, 77), (95, 78), (141, 157), (174, 176), (78, 112), (75, 58),
            (228, 211), (176, 193), (112, 115), (58, 41), (245, 228), (193, 194), (115, 133), (41, 24),
            (211, 193), (194, 211), (133, 134), (24, 7), (193, 142), (121, 139), (77, 93), (116, 110),
            (142, 141), (173, 176), (60, 59), (150, 133), (141, 158), (123, 141), (59, 75), (133, 115),
            (157, 156), (141, 78), (43, 59), (115, 95), (156, 155), (139, 157), (93, 110), (95, 77),
            (155, 154), (157, 175), (110, 117), (108, 110), (158, 157), (175, 95), (91, 172), (110, 93),
            (157, 156), (172, 175), (75, 91), (118, 117), (156, 155), (171, 174), (91, 108), (77, 60),
            (155, 154), (95, 77), (108, 116), (60, 43), (195, 193), (170, 171), (117, 118), (43, 26),
            (197, 146), (171, 173)
        ], mistake: .move(from: 118, to: 135), capture: .move(from: 26, to: 9))
    }
}
