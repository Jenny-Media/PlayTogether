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
    func testDisplayOnlyPresentsLastChoice() async throws {
        let display = YashiDisplay()
        let locale = Locale(identifier: "zh-Hans")
        await display.show(.go, locale: locale, animate: false)
        let first = try XCTUnwrap(display.current)
        let stale = Task { await display.show(.xiangqi, locale: locale, animate: true) }
        await Task.yield()
        stale.cancel()
        await display.show(.go, locale: locale, animate: false)
        await stale.value
        XCTAssertTrue(display.current === first)
        XCTAssertGreaterThan(abs(first.hinge.orientation.angle), 1.5)
        let superseded = Task { await display.show(.junqi, locale: locale, animate: true) }
        await Task.yield()
        superseded.cancel()
        await display.show(.star, locale: locale, animate: false)
        await superseded.value
        XCTAssertEqual(display.current?.game, .star)
        XCTAssertEqual(display.root.children.count, 1)
        XCTAssertNil(first.base.parent)
    }

    @MainActor
    func testAllDisplaySetsFitInsideTheirCases() async throws {
        let display = YashiDisplay()
        for title in BoardTitle.allCases {
            await display.show(title, locale: Locale(identifier: "en"), animate: false)
            let box = try XCTUnwrap(display.current)
            XCTAssertEqual(box.game, title)
            XCTAssertFalse(box.contents.children.isEmpty)
            XCTAssertEqual(display.root.children.count, 1)
            box.setOpen(false, animated: false)
            let bounds = box.contents.visualBounds(relativeTo: box.base)
            XCTAssertLessThanOrEqual(bounds.max.x, 0.46, title.rawValue)
            XCTAssertGreaterThanOrEqual(bounds.min.x, -0.46, title.rawValue)
            XCTAssertLessThanOrEqual(bounds.max.y, 0.225, title.rawValue)
            XCTAssertGreaterThanOrEqual(bounds.min.y, -0.225, title.rawValue)
            XCTAssertLessThanOrEqual(bounds.max.z, 0.255, title.rawValue)
            XCTAssertGreaterThanOrEqual(bounds.min.z, 0.046, title.rawValue)
            if title != .gomoku { XCTAssertNotNil(YashiTokenIcon.icons[title]) }
        }
    }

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

    @MainActor
    func testLeavingStudyRestoresEachWindowEvenIfSceneHasAlreadyGone() {
        let study = YashiStudy()
        let desks = [YashiDeskModel(), YashiDeskModel()]
        study.visible = true
        for desk in desks {
            let mount = YashiMount()
            mount.window = desk
            study.gameTables[UUID()] = mount
            desk.isEnabled = false
        }
        study.leaveStudy()
        XCTAssertFalse(study.visible)
        XCTAssertTrue(desks.allSatisfy { $0.isEnabled })
        XCTAssertEqual(study.gameTables.count, 2)
    }

    @MainActor
    func testTiltedDragTracksMotionInBothDirectionsAndOnSurface() {
        for (angle, bearing, point, dz, expected) in [
            (32.0, 90.0, CGPoint(x: -191.055, y: -272.50), 129.539, CGPoint(x: -272.0, y: -272.50)),
            (47.0, 0.0, CGPoint(x: 411.5, y: 201.025), -196.271, CGPoint(x: 411.5, y: 411.5))
        ] {
            let plane = BoardDragPlane(pitch: angle, bearing: bearing)
            let projected = plane.project(point, depthChange: dz)
            XCTAssertEqual(projected.x, expected.x, accuracy: 0.05)
            XCTAssertEqual(projected.y, expected.y, accuracy: 0.05)
            XCTAssertEqual(plane.project(point, depthChange: 0), point)
        }
    }

    @MainActor
    func testDiagonalDragAtObliqueBearings() {
        for pitch in [27.0, 37, 47, 51] {
            let angle = pitch * .pi / 180
            for bearing in stride(from: -180, through: 180, by: 5) {
                let turn = Double(bearing) * .pi / 180
                let plane = BoardDragPlane(pitch: pitch, bearing: Double(bearing))
                let point = CGPoint(x: -188, y: 315)
                // Rotate into desk coordinates, project the motion into the
                // window and resolve the resulting 3D vector back into local space.
                let across = point.x * cos(turn) - point.y * sin(turn)
                let down = (point.x * sin(turn) + point.y * cos(turn)) * cos(angle)
                let local = CGPoint(x: across * cos(turn) + down * cos(angle) * sin(turn),
                                    y: -across * sin(turn) + down * cos(angle) * cos(turn))
                let result = plane.project(local, depthChange: -down * sin(angle))
                XCTAssertEqual(result.x, point.x, accuracy: 0.001)
                XCTAssertEqual(result.y, point.y, accuracy: 0.001)
            }
        }
    }

    @MainActor
    func testUndersideMeetsTableForEveryGame() {
        let variants: [(BoardTitle, CGFloat, YashiOutline?)] = [
            (.go, 1, nil), (.gomoku, 1, nil), (.chess, 1, nil), (.xiangqi, 9.6 / 10.6, nil),
            (.star, 0.875, .star), (.junqi, 1, .cross), (.junqi, 0.76, nil)
        ]
        let layer = YashiModelLayer()
        for (title, aspect, outline) in variants {
            let layout = YashiLayout(size, pose: .spectator, title: title, aspect: aspect, covered: false)
            let margin = title == .chess ? layout.span * 0.32 / 8.64 : 0
            let interior = CGSize(width: layout.span * aspect - 2 * margin, height: layout.span - 2 * margin)
            layer.display([], in: interior, margin: margin, outline: outline)
            let bottom = layer.visualBounds(relativeTo: layer).min.z
            XCTAssertEqual(bottom, -Float(layout.inset), accuracy: 0.01, title.rawValue)
        }
    }

    @MainActor
    func testTableBoundsAtAllBearings() {
        for size in [CGSize(width: 780, height: 490), CGSize(width: 1510, height: 904)] {
            for degrees in 27...51 {
                let pitch = Double(degrees)
                for bearing in -180...180 {
                    let pose = YashiPose(pitch: pitch, yaw: Double(bearing), zoom: 1)
                    let layout = YashiLayout(size, pose: pose, title: .go, aspect: 1, covered: false)
                    let theta = pose.yaw * .pi / 180
                    let x = layout.bowlX, y = layout.bowlY, r = layout.bowlWidth * 0.5
                    let half = layout.span * 0.5
                    // Transform either bowl into board space and find the nearest edge or corner.
                    let dx = max(0, abs(x * cos(theta) + y * sin(theta)) - half)
                    let dy = max(0, abs(y * cos(theta) - x * sin(theta)) - half)
                    XCTAssertGreaterThan(hypot(dx, dy), r)
                    XCTAssertLessThan(x + r, layout.deskWidth * 0.5)
                    XCTAssertLessThan(y + r + abs(layout.deskCenter), layout.deskDepth * 0.5)
                    let radius = half * (abs(sin(theta)) + abs(cos(theta)))
                    XCTAssertLessThan(radius + abs(layout.deskCenter), layout.deskDepth * 0.5)
                    XCTAssertLessThan(radius * cos(pitch * .pi / 180), layout.extent * 0.397)
                    XCTAssertLessThanOrEqual(layout.deskWidth, size.width)
                    var small = pose
                    small.zoom = 0.75
                    let smaller = YashiLayout(size, pose: small, title: .go, aspect: 1, covered: false)
                    XCTAssertGreaterThan(layout.span, smaller.span)
                    XCTAssertEqual(smaller.bowlX, x)
                    XCTAssertEqual(smaller.deskWidth, layout.deskWidth)
                }
            }
        }
    }

    @MainActor
    func testTableViewResetsAndHidesDecorationsBehindModal() {
        var pose = YashiPose.spectator
        for _ in 0..<4 { pose.turn() }
        XCTAssertEqual(pose, .spectator)
        let covered = YashiLayout(size, pose: pose, title: .go, aspect: 1, covered: true)
        XCTAssertEqual(covered.turn, 0)
        XCTAssertEqual(covered.angle, 0)
        XCTAssertFalse(covered.bowls)
        for title in [BoardTitle.go, .gomoku, .junqi, .star, .chess, .xiangqi] {
            let layout = YashiLayout(size, pose: pose, title: title, aspect: 1, covered: false)
            XCTAssertEqual(layout.bowls, title == .go || title == .gomoku)
            XCTAssertEqual(layout.turn, pose.yaw)
            XCTAssertEqual(layout.angle, title == .chess ? 37 : pose.pitch)
        }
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
