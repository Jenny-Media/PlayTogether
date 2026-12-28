import XCTest
@testable import JunqiCore

final class TeamDefenseTests: XCTestCase {
    private let board = JunqiBoard(variant: .teamHidden)

    // Small projected positions with explicit rank domains. Each rank
    // retains the number of physical copies in the deployment.
    private func army(_ domains: [Int: [JunqiRank]]) -> HiddenArmy {
        var slots = [Int](repeating: -1, count: board.rows * board.columns)
        var masks = [UInt32]()
        for (p, ranks) in domains {
            slots[p] = masks.count
            masks.append(HiddenArmy.mask(ranks.contains))
        }
        return HiddenArmy(slots: slots, allowed: masks)
    }

    private func position(_ owners: [Int: Int]) -> [JunqiPiece?] {
        var cells = [JunqiPiece?](repeating: nil, count: board.rows * board.columns)
        for (p, owner) in owners { cells[p] = JunqiPiece(owner: owner, rank: nil) }
        return cells
    }

    func testRailDefenseDependsOnBothRanksAndTheReply() {
        var cells = position([110: 3, 154: 0])
        func defense(_ ranks: [JunqiRank]) -> TeamDefense {
            TeamDefense(board: board, position: cells, partner: 3, army: army([110: ranks]),
                        flags: [], attackers: [154], later: army([154: [.bomb, .engineer, .platoon]]))
        }
        let known = defense([.engineer])
        // Only an engineer reaches the target. It stops two bombs and
        // three engineers, but loses to all three platoons.
        XCTAssertEqual(known.coverage(on: cells, mustWin: false), TeamDefense.full * 5 / 8)
        let unknown = defense([.engineer, .bomb])
        XCTAssertEqual(unknown.coverage(on: cells, mustWin: false), TeamDefense.full * 3 / 8)
        for point in [137, 171] { cells[point] = JunqiPiece(owner: 2, rank: nil) }
        XCTAssertEqual(known.coverage(on: cells, mustWin: false), 0)
    }

    func testCounterflagCanWinBeforeImmobilization() {
        var cells = position([154: 0, 171: 3, 24: 3, 7: 2])
        func defense(known: Bool) -> TeamDefense {
            TeamDefense(board: board, position: cells, partner: 3, army: army([171: [.bomb], 24: [.company]]),
                        flags: [(7, known)], attackers: [154], later: army([154: [.army, .engineer]]))
        }
        let certain = defense(known: true)
        let possible = defense(known: false)
        XCTAssertEqual(possible.coverage(on: cells, mustWin: false), TeamDefense.full)
        XCTAssertEqual(possible.coverage(on: cells, mustWin: true), TeamDefense.full / 2)
        XCTAssertEqual(certain.coverage(on: cells, mustWin: true), TeamDefense.full)
        cells[24] = nil
        XCTAssertEqual(certain.coverage(on: cells, mustWin: true), 0)
        XCTAssertEqual(certain.coverage(on: cells, mustWin: false), TeamDefense.full)
        cells[171] = nil
        XCTAssertEqual(certain.coverage(on: cells, mustWin: false), 0)
    }
}
