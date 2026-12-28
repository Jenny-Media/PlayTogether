import XCTest
@testable import JunqiCore

final class TeamMobilityTests: XCTestCase {
    private let board = JunqiBoard(variant: .teamHidden)
    private let view = JunqiView(variant: .teamHidden, startingSeat: 2)

    private func mobility(_ cells: [JunqiPiece?]) -> TeamMobility {
        let result = TeamMobility(board: board, position: cells, seat: 2, origins: board.points)
        XCTAssertEqual(result.canPlay, view.canPlay(2, on: cells))
        return result
    }

    func testBlockedPieceCanBeReleasedByPartnerButHeadquartersCannot() {
        var cells = view.pieces
        cells[7] = JunqiPiece(owner: 2, rank: .flag)
        cells[9] = JunqiPiece(owner: 2, rank: .commander)
        XCTAssertFalse(mobility(cells).canRecover)
        cells[6] = JunqiPiece(owner: 2, rank: .brigade)
        cells[23] = JunqiPiece(owner: 0, rank: .company)
        let boxed = mobility(cells)
        XCTAssertFalse(boxed.canPlay)
        XCTAssertTrue(boxed.canRecover)
        XCTAssertTrue(board.targets(from: 23, for: 0, pieces: cells).contains(24))
        JunqiBattle.apply(nil, from: 23, to: 24, on: &cells)
        XCTAssertTrue(mobility(cells).canPlay)
    }

    func testFourthPlayerCanTradeLastPlayablePieceButCannotTakeOccupiedCamp() {
        var cells = view.pieces
        cells[6] = JunqiPiece(owner: 2, rank: .commander)
        cells[7] = JunqiPiece(owner: 2, rank: .flag)
        cells[23] = JunqiPiece(owner: 2, rank: .mine)
        cells[61] = JunqiPiece(owner: 1, rank: .engineer)
        cells[60] = JunqiPiece(owner: 2, rank: .bomb)
        let exposed = mobility(cells)
        XCTAssertTrue(exposed.canThreaten(from: 61, board: board))
        XCTAssertTrue(exposed.needsCheck(at: 60))
        XCTAssertTrue(board.targets(from: 61, for: 1, pieces: cells).contains(60))
        JunqiBattle.apply(.bothRemoved, from: 61, to: 60, on: &cells)
        XCTAssertFalse(mobility(cells).canPlay)
        cells[59] = JunqiPiece(owner: 2, rank: .bomb)
        cells[60] = JunqiPiece(owner: 1, rank: .engineer)
        XCTAssertFalse(board.targets(from: 60, for: 1, pieces: cells).contains(59))
        XCTAssertTrue(mobility(cells).secure)
    }

    func testTwoOriginsCanLoseTheirOnlySharedCampInOneMove() {
        var cells = view.pieces
        for p in [23, 25] {
            cells[p] = JunqiPiece(owner: 2, rank: .engineer)
            for t in board.exits(from: p, for: 2, pieces: cells) where t != 41 {
                cells[t] = JunqiPiece(owner: 0, rank: .company)
            }
        }
        cells[58] = JunqiPiece(owner: 1, rank: .battalion)
        for p in [23, 25] { XCTAssertEqual(board.targets(from: p, for: 2, pieces: cells), [41]) }
        let shared = mobility(cells)
        XCTAssertEqual(shared.independent, 1)
        XCTAssertTrue(shared.needsCheck(at: 41))
        XCTAssertTrue(shared.canThreaten(from: 58, board: board))
        XCTAssertTrue(board.targets(from: 58, for: 1, pieces: cells).contains(41))
        JunqiBattle.apply(nil, from: 58, to: 41, on: &cells)
        XCTAssertFalse(mobility(cells).canPlay)
    }

    func testOrdinaryReachKeepsStraightRailsAndDiagonalCampRoads() {
        for p in board.points {
            var cells = view.pieces
            cells[p] = JunqiPiece(owner: 1, rank: .platoon)
            for t in board.targets(from: p, for: 1, pieces: cells) {
                XCTAssertTrue(board.mayReach(from: p, to: t, turning: false), "Lost route \(p) to \(t)")
            }
        }
    }

    func testBentRailCanTradeTheLastBombButCannotDefeatACommander() {
        var cells = view.pieces
        cells[110] = JunqiPiece(owner: 1, rank: .engineer)
        for rank in [JunqiRank.bomb, .engineer, .commander] {
            cells[154] = JunqiPiece(owner: 2, rank: rank)
            XCTAssertTrue(board.targets(from: 110, for: 1, pieces: cells).contains(154))
            let estimate = mobility(cells)
            var after = cells
            JunqiBattle.apply(.resolve(.engineer, against: rank), from: 110, to: 154, on: &after)
            XCTAssertEqual(estimate.canThreaten(from: 110, board: board), !view.canPlay(2, on: after))
        }
    }

    func testGeometricFilterRetainsEveryEngineerRoute() {
        for p in board.points {
            var cells = view.pieces
            cells[p] = JunqiPiece(owner: 1, rank: .engineer)
            for t in board.targets(from: p, for: 1, pieces: cells) {
                XCTAssertTrue(board.mayReach(from: p, to: t), "Lost route \(p) to \(t)")
            }
        }
    }
}
