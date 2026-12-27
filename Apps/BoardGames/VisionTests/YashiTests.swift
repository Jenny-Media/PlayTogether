import BoardKit
import ChessCore
import GoCore
import GomokuCore
import JunqiCore
@testable import PlayTogetherKit
import RealityKit
import StarCore
import XCTest
import XiangqiCore
@testable import BoardGames

final class YashiTests: XCTestCase {
    @MainActor
    func testStudyClosesIfLastWindowDisappearsDuringPresentation() {
        let study = YashiStudy()
        let id = UUID()
        study.windows.insert(id)
        study.transitioning = true
        study.windows.remove(id)
        XCTAssertFalse(study.shouldClose)
        study.visible = true
        XCTAssertTrue(study.shouldClose)
        study.windows.insert(id)
        XCTAssertFalse(study.shouldClose)
        study.visible = false
        study.isolatedPassthrough = true
        study.windows.remove(id)
        XCTAssertTrue(study.shouldClose)
    }

    private let size = CGSize(width: 600, height: 600)

    @MainActor
    func testProjectionMatchesHitTargetsAndRemovesRewoundPieces() throws {
        let layer = YashiModelLayer()
        var gomoku = GomokuGame()
        XCTAssertTrue(gomoku.place(.init(row: 3, column: 4), by: .black))
        for flipped in [false, true] {
            let grid = BoardGrid(rows: 15, columns: 15, style: .intersections, size: size, flipped: flipped)
            let pieces = YashiPositions.gomoku(gomoku, grid: grid)
            XCTAssertEqual(pieces.first?.center, grid.center(.init(row: 3, column: 4)))
            layer.display(pieces, in: size, margin: 0)
            XCTAssertEqual(layer.children.count, 2)
            layer.display([], in: size, margin: 0)
            XCTAssertEqual(layer.children.count, 1)
        }
        for n in GoSize.allCases {
            var go = GoGame(size: n)
            XCTAssertTrue(go.play(.place(1), by: .black))
            let grid = BoardGrid(rows: n.rawValue, columns: n.rawValue, style: .intersections, size: size)
            XCTAssertEqual(YashiPositions.go(go, grid: grid).first?.center, grid.center(.init(row: 0, column: 1)))
            XCTAssertTrue(YashiPositions.go(go, grid: grid, removing: [1]).isEmpty)
        }
        let chess = BoardGrid(rows: 8, columns: 8, style: .squares, size: size)
        let pieces = YashiPositions.chess(ChessGame(), grid: chess, selected: .init(row: 7, column: 4))
        XCTAssertEqual(pieces.count, 32)
        let overhead = YashiPositions.chess(ChessGame(), grid: chess, angled: false)
        XCTAssertEqual(overhead.map(\.center), pieces.map(\.center))
        XCTAssertTrue(overhead.allSatisfy { $0.kind == .disk })
        XCTAssertEqual(pieces.filter(\.raised).count, 1)
        layer.display(pieces, in: size, margin: 0)
        XCTAssertEqual(layer.children.count, 33)
        let xq = BoardGrid(rows: 10, columns: 9, style: .intersections, size: size)
        XCTAssertEqual(YashiPositions.xiangqi(XiangqiGame(), grid: xq).count, 32)
        for n in StarGame.supportedSeatCounts {
            let game = try XCTUnwrap(StarGame(seatCount: n))
            for rotation in 0..<6 {
                let grid = StarBoard(size: size, clockwiseSteps: rotation)
                let marbles = YashiPositions.star(game, grid: grid)
                XCTAssertEqual(marbles.count, n * 10)
                for marble in marbles {
                    let p = try XCTUnwrap(grid.hitTest(marble.center))
                    XCTAssertEqual(marble.kind, .marble(try XCTUnwrap(game.piece(at: p))))
                }
            }
        }
    }

    func testHiddenRanksNeverChangeTheSpatialModel() throws {
        for variant in [JunqiVariant.hidden, .teamHidden] {
            var game = JunqiGame(variant: variant)
            let board = JunqiBoard(variant: variant)
            for seat in 0..<variant.seatCount {
                XCTAssertTrue(game.play(.deploy(board.deployment(for: seat)), by: seat))
            }
            let spectator = game.view(for: nil)
            XCTAssertTrue(spectator.pieces.allSatisfy { $0?.rank == nil })
            for rotation in 0..<4 {
                let grid = JunqiGrid(board: board, size: size, rotation: rotation)
                let publicTiles = YashiPositions.junqi(JunqiDisplay(view: spectator), grid: grid)
                XCTAssertFalse(publicTiles.isEmpty)
                for seat in 0..<variant.seatCount {
                    let own = JunqiDisplay(view: game.view(for: seat))
                    XCTAssertEqual(YashiPositions.junqi(own, grid: grid), publicTiles)
                }
            }
        }
    }

    func testMagnifiedRegionsCoverAllPointsFromEitherSeat() {
        for n in [13, 15, 19] {
            for flipped in [false, true] {
                var seen = Set<BoardPoint>()
                for sector in 0..<9 {
                    let region = YashiRegion(side: n, sector: sector, flipped: flipped)
                    let cells = (0..<(region.count * region.count)).map(region.point)
                    XCTAssertEqual(Set(cells).count, cells.count)
                    XCTAssertTrue(cells.allSatisfy { (0..<n).contains($0.row) && (0..<n).contains($0.column) })
                    let topLeft = region.point(at: 0)
                    XCTAssertEqual(topLeft.row, flipped ? n - region.row - 1 : region.row)
                    XCTAssertEqual(topLeft.column, flipped ? n - region.column - 1 : region.column)
                    seen.formUnion(cells)
                }
                XCTAssertEqual(seen.count, n * n)
            }
        }
    }

    @MainActor
    func testBatchedStonesRoundTripAndReuse() throws {
        let layer = YashiModelLayer()
        let grid = BoardGrid(rows: 19, columns: 19, style: .intersections, size: size)
        let pieces = (0..<361).map { i in
            YashiPiece(.stone(black: i.isMultiple(of: 2)), grid.center(.init(row: i / 19, column: i % 19)), grid.step)
        }
        layer.display(pieces, in: size, margin: 0)
        let entities = layer.children.map(\.id)
        XCTAssertEqual(entities.count, 3)
        let batches = layer.children.compactMap { $0.components[MeshInstancesComponent.self] }
        let counts = batches.compactMap { $0[partIndex: 0]?.data.instanceCount }
        XCTAssertEqual(counts.sorted(), [180,181])
        layer.display(pieces, in: size, margin: 0)
        XCTAssertEqual(layer.children.map(\.id), entities)
        layer.display(Array(pieces.prefix(10)), in: size, margin: 0)
        XCTAssertEqual(layer.children.count, 11)
        XCTAssertFalse(layer.children.contains { $0.components.has(MeshInstancesComponent.self) })
        layer.display([], in: size, margin: 0)
        XCTAssertEqual(layer.children.count, 1)
        XCTAssertNotNil(YashiCraft.wood)
        XCTAssertNotNil(YashiCraft.walnutMap)
        XCTAssertNotNil(YashiCraft.image("Stillwater"))
    }

    @MainActor
    func testDenseBoardUpdateCost() {
        let layer = YashiModelLayer()
        let grid = BoardGrid(rows: 19, columns: 19, style: .intersections, size: size)
        let stones = (0..<361).map { i in
            YashiPiece(.stone(black: i.isMultiple(of: 2)), grid.center(.init(row: i / 19, column: i % 19)), grid.step)
        }
        let rewind = Array(stones.dropLast(10))
        layer.display(stones, in: size, margin: 0)
        let clock = ContinuousClock()
        let elapsed = clock.measure {
            for i in 0..<100 { layer.display(i.isMultiple(of: 2) ? rewind : stones, in: size, margin: 0) }
        }
        print("Yashi dense layer, 100 alternating updates in \(elapsed)")
        XCTAssertEqual(layer.children.count, 3)
    }

    private final class Store: NearbyHostStorage {
        let namespace = UUID().uuidString
        var data: Data?
        var fail = false
        func read(gameID: String) throws -> Data? { data }
        func write(_ data: Data, gameID: String, creating: Bool) throws {
            guard !fail else { throw NearbyRoomError.checkpointFailed }
            self.data = data
        }
        func remove(gameID: String) { data = nil }
    }

    @MainActor
    func testSuspendReleasesOwnershipButRetainsRoomUntilExplicitEnd() throws {
        let store = Store()
        let recovery = NearbyHostRecovery(storage: store, rulesVersion: "1")
        let host = GroupSession.forGroups(recovery: recovery)
        for title in BoardTitle.allCases {
            let room = try GameRoom<BoardGroup>.gathering(title.newRound(), host: "A")
            try host.host(room, name: "A", advertise: false)
            try host.saveAndSuspendHost()
            XCTAssertNil(host.snapshot)
            XCTAssertTrue(host.leave())
            XCTAssertEqual(try host.savedHost()?.id, room.id)
            try host.restoreHost(advertise: false)
            XCTAssertEqual(host.snapshot?.roomID, room.id)
            XCTAssertEqual(host.hostRoom?.game.round.title, title)
            XCTAssertTrue(host.leave())
            XCTAssertNil(store.data)
        }
    }

    @MainActor
    func testFailedSuspendDoesNotLoseHostOwnership() throws {
        let store = Store()
        let host = GroupSession.forGroups(recovery: .init(storage: store, rulesVersion: "1"))
        let room = try GameRoom<BoardGroup>.gathering(BoardTitle.chess.newRound(), host: "Host")
        try host.host(room, name: "Host", advertise: false)
        let previous = store.data
        store.fail = true
        XCTAssertThrowsError(try host.saveAndSuspendHost())
        XCTAssertTrue(host.isHost)
        XCTAssertEqual(host.error, .checkpointFailed)
        XCTAssertEqual(store.data, previous)
        store.fail = false
        XCTAssertTrue(host.leave())
    }
}
