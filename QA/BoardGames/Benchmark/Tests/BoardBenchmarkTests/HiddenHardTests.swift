import JunqiCore
import XCTest
@testable import BoardBenchmark

/// Adjacent levels alone miss players who never contest a quiet board.
final class HiddenHardTests: XCTestCase {
    func testHardTakesTheFlagAgainstAShuttle() throws {
        var rng = Generator(seed: 22)
        var game = try rng.junqi(.hidden).position
        // Hard used to circle 10 → 11 → 15 → 10 until the 240th ply.
        while let seat = game.turn {
            let shuttle = game.moveCount.isMultiple(of: 4)
                ? JunqiMove.move(from: 35, to: 36) : .move(from: 36, to: 35)
            let move = try seat == 0 ? shuttle : XCTUnwrap(game.computerMove(difficulty: .hard))
            guard game.play(move, by: seat) else { return XCTFail("Illegal move at \(game.moveCount)") }
        }
        XCTAssertEqual(game.result, .win(1))
    }

    func testHardEngagesAPassivePlayer() throws {
        var draws = 0, wins = 0
        for seed in 1...128 {
            var rng = Generator(seed: UInt64(seed))
            var game = try rng.junqi(.hidden).position
            var attacked = false
            while let seat = game.turn {
                let view = game.view(for: seat)
                let move: JunqiMove
                if seat == 0 {
                    let legal = view.board.points.flatMap { p in view.targets(from: p).map { (p, $0) } }
                    let rear = legal.filter { $0.0 >= 35 && $0.1 >= 35 && view.pieces[$0.1] == nil }
                    let (from, to) = try rear.isEmpty ? XCTUnwrap(legal.first) : rng.pick(rear)
                    move = .move(from: from, to: to)
                } else {
                    move = try XCTUnwrap(game.computerMove(difficulty: .hard))
                    if case .move(_, let to) = move, view.pieces[to] != nil { attacked = true }
                }
                guard game.play(move, by: seat) else { return XCTFail("Illegal move on seed \(seed)") }
            }
            if game.result == .win(1) { wins += 1 }
            if game.result == .draw {
                draws += 1
                XCTAssertTrue(attacked, "No Hard attack on seed \(seed)")
            }
        }
        print("Hidden Hard vs passive, 128 games, \(wins) Hard wins and \(draws) draws")
    }

    func testHardSelfPlayAvoidsLongQuietCycles() throws {
        var draws = 0
        for seed in 1...128 {
            var rng = Generator(seed: UInt64(seed))
            var game = try rng.junqi(.hidden).position
            var boards = [[JunqiPiece?]](), moves = [JunqiMove]()
            var streak = Array(repeating: 0, count: 64)
            while let seat = game.turn {
                let view = game.view(for: seat)
                let move = try XCTUnwrap(game.computerMove(difficulty: .hard))
                let i = moves.count
                for period in stride(from: 2, through: min(i, 62), by: 2) {
                    let repeated = moves[i - period] == move && boards[i - period] == view.pieces
                    streak[period] = repeated ? streak[period] + 1 : 0
                    if streak[period] > 40 { return XCTFail("Seed \(seed) repeats every \(period) plies") }
                }
                boards.append(view.pieces)
                moves.append(move)
                guard game.play(move, by: seat) else { return XCTFail("Illegal move on seed \(seed)") }
            }
            if game.result == .draw { draws += 1 }
        }
        print("Hidden Hard self-play, 128 games, \(draws) draws")
    }
}
