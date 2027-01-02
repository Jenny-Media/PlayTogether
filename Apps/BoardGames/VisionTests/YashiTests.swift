import BoardKit
import ChessCore
import GoCore
import GomokuCore
import JunqiCore
@testable import PlayTogetherKit
import RealityKit
import StarCore
import SwiftUI
import XCTest
import XiangqiCore
@testable import BoardGames

final class YashiTests: XCTestCase {
    func testHomeActionsLeaveRoomAboveTheSystemBar() {
        for h in stride(from: CGFloat(660), through: 1060, by: 5) {
            let footer = YashiHomeLayout(height: h)
            XCTAssertGreaterThan(footer.controlsDepth, footer.span * 0.21)
            XCTAssertLessThanOrEqual(footer.controlsDepth, h * 0.10)
            XCTAssertGreaterThanOrEqual(footer.railTop, h * 0.60)
            XCTAssertGreaterThanOrEqual(footer.pickerTop - footer.railTop - footer.railHeight, 10)
            XCTAssertGreaterThanOrEqual(footer.actionsTop - footer.pickerTop - footer.pickerHeight, 10)
            XCTAssertGreaterThanOrEqual(footer.pickerHeight, 56)
            XCTAssertGreaterThanOrEqual(footer.actionsHeight, 54)
            XCTAssertLessThanOrEqual(footer.actionsTop + footer.actionsHeight + 52, h + 0.001)
        }
    }

    @MainActor
    func testWindowIsDefaultAndExistingChoicesArePreserved() throws {
        let suite = "test.board-display." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        XCTAssertEqual(BoardDisplay.initial(in: defaults), .window)
        XCTAssertNil(defaults.object(forKey: BoardDisplay.key))
        defaults.set("unrecognized", forKey: BoardDisplay.key)
        XCTAssertEqual(BoardDisplay.initial(in: defaults), .window)
        defaults.set("window", forKey: BoardDisplay.key)
        XCTAssertEqual(BoardDisplay.initial(in: defaults), .window)
        defaults.set("free", forKey: BoardDisplay.key)
        XCTAssertEqual(BoardDisplay.initial(in: defaults), .free)
    }

    @MainActor
    func testOpeningEmptyGamePublishesAValidProjection() {
        let projection = FreePieceProjection()
        XCTAssertFalse(projection.published)
        projection.publish([])
        XCTAssertTrue(projection.published)
        XCTAssertTrue(projection.pieces.isEmpty)
    }

    @MainActor
    func testNumberedFaceExtendsOnlyTheXiangqiWood() {
        for title in BoardTitle.allCases {
            let board = FreeBoardGeometry(title: title, aspect: title.newRound().view(for: 0).boardAspect)
            if title != .xiangqi {
                XCTAssertEqual(board.faceHeight, board.size.height)
                continue
            }
            XCTAssertEqual(board.size.width, 960, accuracy: 0.01)
            XCTAssertEqual(board.size.height, 1060, accuracy: 0.01)
            XCTAssertEqual(board.faceHeight, 1220, accuracy: 0.01)
            XCTAssertEqual(board.size.width / board.faceHeight, XiangqiFace.spatialAspect, accuracy: 0.0001)
            let grid = BoardGrid(rows: 10, columns: 9, style: .intersections, size: board.size)
            // The ray to the nearest stroke in the far margin clears a
            // back-rank disk at the default seat, including its raised lip.
            let edge = grid.center(.init(row: 0, column: 4))
            let aim = CGPoint(x: edge.x, y: -board.fileBand / 2 + grid.step * 0.19)
            let hit = projected(aim, on: board, height: grid.step * YashiPiece.diskHitHeight)
            XCTAssertLessThan(hit.y, edge.y - grid.step * 0.43)
            XCTAssertEqual(grid.step, 100, accuracy: 0.01)
        }
    }

    @MainActor
    func testStripHingesOnlyAtTheNearEdgeOfEveryBoard() throws {
        for title in BoardTitle.allCases {
            let geometry = FreeBoardGeometry(title: title, aspect: title.newRound().view(for: 0).boardAspect)
            let rig = FreeBoardRig(geometry: geometry)
            for size: SIMD3<Float> in [[0.4,0.08,0], [0.8,0.35,0]] {
                for angle: Float in [-90, -45, 0] {
                    let board = Transform(rotation: pitch(angle), translation: [0.1, -0.2, -0.85])
                    let strip = try XCTUnwrap(rig.stripTransform(board: board, size: size))
                    let up = strip.rotation.act([0,1,0])
                    let half = up * size.y * strip.scale.y / 2
                    XCTAssertLessThan((strip.translation + half).y, -geometry.fullHeight / 2 - 0.01, title.rawValue)
                    XCTAssertGreaterThan((strip.translation - half).z, 0)
                    XCTAssertEqual(strip.translation.x, 0)
                    if size.y < 0.1 {
                        XCTAssertEqual(up.z, angle == -90 ? 0.5 : angle == 0 ? 0 : 0.259, accuracy: 0.002)
                    }
                    XCTAssertLessThanOrEqual((strip.translation + half).z, 0.0491)
                }
            }
        }
    }

    @MainActor
    func testStripNeverSwitchesEdgesWhenRolledTranslatedOrTurnedAround() throws {
        let rig = FreeBoardRig(geometry: .init(title: .xiangqi, aspect: 9.6/10.6))
        let size = SIMD3<Float>(0.4, 0.08, 0)
        let reference = try XCTUnwrap(rig.stripTransform(board: Transform(), size: size))
        for angle: Float in [0, 0.6, .pi / 2, .pi] {
            let roll = simd_quatf(angle: angle, axis: [0,0,1])
            let yaw = simd_quatf(angle: angle, axis: [0,1,0])
            let board = Transform(rotation: yaw * roll, translation: [angle, -0.2, -0.7])
            let local = try XCTUnwrap(rig.stripTransform(board: board, size: size))
            XCTAssertEqual(local.matrix, reference.matrix)
            let world = Transform(matrix: board.matrix * local.matrix)
            XCTAssertGreaterThan(dot(world.rotation.act([1,0,0]), board.rotation.act([1,0,0])), 0.999)
        }
    }

    @MainActor
    func testStripScalesWithBoardAndLimitsExtremeButtonSizes() throws {
        let rig = FreeBoardRig(geometry: .init(title: .go, aspect: 1))
        let size = SIMD3<Float>(0.4, 0.08, 0)
        let reference = try XCTUnwrap(rig.stripTransform(board: Transform(), size: size))
        for scale: Float in [0.35, 0.75, 1, 1.2, 2.1] {
            let board = Transform(scale: .init(repeating: scale))
            let strip = try XCTUnwrap(rig.stripTransform(board: board, size: size))
            XCTAssertEqual(strip.scale.x * scale, reference.scale.x * min(1.30, max(0.75, scale)), accuracy: 0.001)
        }
        XCTAssertNil(rig.stripTransform(board: Transform(), size: .zero))
        XCTAssertNil(rig.stripTransform(board: Transform(scale: .zero), size: size))
    }

    @MainActor
    func testFullZoomKeepsTheStripInFrontDuringGripReleaseAndRestore() throws {
        let eye = SIMD3<Float>(0.7, 1.5, -0.4)
        let head = Transform(translation: eye).matrix
        let forward = normalize(SIMD3<Float>(-1, 0, -1))
        for title in BoardTitle.allCases {
            let geometry = FreeBoardGeometry(title: title, aspect: title.newRound().view(for: 0).boardAspect)
            let rig = FreeBoardRig(geometry: geometry)
            rig.place(head: head, controls: eye + forward)
            let original = rig.root.transform
            let placement = rig.placement
            func check(_ board: Transform) throws {
                XCTAssertEqual(board.scale.x, 2, accuracy: 0.001)
                XCTAssertEqual(board.translation.y, original.translation.y, accuracy: 0.001)
                for size: SIMD3<Float> in [[0.4,0.08,0], [0.8,0.35,0], [0.8,0.54,0]] {
                    let strip = try XCTUnwrap(rig.stripTransform(board: board, size: size))
                    for x in [-size.x / 2, size.x / 2] {
                        for y in [-size.y / 2, size.y / 2] {
                            let corner = board.matrix * strip.matrix * SIMD4<Float>(x, y, 0, 1)
                            let depth = dot(corner - SIMD4(eye, 1), SIMD4(forward, 0))
                            XCTAssertGreaterThanOrEqual(depth, 0.099, title.rawValue)
                        }
                    }
                }
            }
            placement.begin(rig.root, automatic: false)
            placement.update(rig.root)
            XCTAssertLessThan(length(placement.content.position), 0.001)
            rig.root.scale = .init(repeating: 2)
            let pose = FreeBoardPose(geometry: geometry, origin: original, current: rig.root.transform)
            placement.update(rig.root)
            let preview = placement.content.transformMatrix(relativeTo: rig.world)
            try check(Transform(matrix: preview))
            placement.release(cancelled: false)
            placement.end(rig.root)
            try check(rig.root.transform)
            XCTAssertLessThan(distance(preview.columns.3, rig.root.transform.matrix.columns.3), 0.001)
            XCTAssertEqual(placement.content.position, .zero)
            rig.place(head: head, controls: eye + forward, returning: pose)
            try check(rig.root.transform)
            rig.placement.align(rig.root, to: .vertical, animated: false)
            rig.root.position = original.translation
            rig.placement.align(rig.root, to: .horizontal, animated: false)
            try check(rig.root.transform)
        }
    }

    @MainActor
    func testPrintedFaceReactsOnlyToTheBoardPattern() throws {
        let locale = Locale(identifier: "zh-Hans")
        for title in BoardTitle.allCases {
            var round = title.newRound()
            let first = FreeBoardInputs(position: round.view(for: 0))
            let pattern = FreeFacePattern(first, locale: locale)
            let rig = FreeBoardRig(geometry: .init(title: title, aspect: first.position.boardAspect))
            XCTAssertTrue(rig.printFace(first, locale: locale), title.rawValue)
            let move = try XCTUnwrap(round.computerMove(difficulty: .easy))
            try round.apply(move, by: 0)
            var next = FreeBoardInputs(position: round.view(for: 0))
            XCTAssertEqual(pattern, FreeFacePattern(next, locale: locale), title.rawValue)
            next.flipped.toggle()
            XCTAssertNotEqual(pattern, FreeFacePattern(next, locale: locale))
        }
    }

    @MainActor
    func testMagnificationKeepsTheSameWindowField() {
        for title in [BoardTitle.go, .gomoku] {
            var inputs = FreeBoardInputs(position: title.newRound(goSize: .nineteen).view(for: 0))
            let size = CGSize(width: 720, height: 660)
            let base = BoardWindowLayout(size: size, inputs: inputs)
            for focus in [YashiFocus.picking, .detail(3)] {
                inputs.focus = focus
                let zoom = BoardWindowLayout(size: size, inputs: inputs)
                XCTAssertEqual(base.boardWidth, zoom.boardWidth)
                XCTAssertEqual(base.rail, zoom.rail)
            }
        }
    }

    @MainActor
    func testUnmeasuredSurfaceCannotTakeTheWindow() async {
        let rig = FreeBoardRig(geometry: .init(title: .go, aspect: 1))
        let projection = FreePieceProjection()
        XCTAssertFalse(projection.published)
        projection.publish([])
        XCTAssertTrue(projection.published, "Empty intersections still describe a valid board")
        let ready = await rig.waitForSurface(projection, timeout: .milliseconds(10))
        XCTAssertFalse(ready, "Missing attachments must keep the window visible")
        rig.carrier.position = [0, 1, 0]
        XCTAssertFalse(rig.stage(nil, eye: nil))
        rig.finishTransfer()
        XCTAssertEqual(rig.carrier.position, .zero, "Tracking loss resets the staged pose")
    }

    func testWindowWaitsForTheEnabledModelToDraw() {
        let start = ContinuousClock.now
        let reveal = BoardReveal(firstFrame: 99, enabledAt: start)
        XCTAssertFalse(reveal.ready(frame: 110, now: start + .milliseconds(20)))
        XCTAssertFalse(reveal.ready(frame: 101, now: start + .seconds(1)))
        XCTAssertTrue(reveal.ready(frame: 102, now: start + .milliseconds(280)))
        let retry = BoardReveal(firstFrame: 102, enabledAt: start + .milliseconds(285))
        XCTAssertFalse(retry.ready(frame: 110, now: start + .milliseconds(300)))
    }

    func testStationaryCutKeepsTheWindowThroughTheLateMeshRefresh() {
        let start = ContinuousClock.now
        let reveal = BoardReveal(firstFrame: 40, enabledAt: start)
        XCTAssertTrue(reveal.ready(frame: 60, now: start + .milliseconds(280)))
        XCTAssertFalse(reveal.ready(frame: 90, now: start + .milliseconds(450), stationary: true))
        XCTAssertFalse(reveal.ready(frame: 92, now: start + .milliseconds(535), opaqueSince: 90, stationary: true))
        XCTAssertTrue(reveal.ready(frame: 93, now: start + .milliseconds(535), opaqueSince: 90, stationary: true))
        let retry = BoardReveal(firstFrame: 100, enabledAt: start + .milliseconds(600))
        XCTAssertFalse(retry.ready(frame: 120, now: start + .milliseconds(950), stationary: true))
    }

    func testChessCannotSpendItsOpaqueFramesWhileWarmingTheSculptures() {
        let start = ContinuousClock.now
        let reveal = BoardReveal(firstFrame: 6, enabledAt: start)
        XCTAssertFalse(reveal.modelsReady(frame: 45, now: start + .milliseconds(120)))
        XCTAssertFalse(reveal.modelsReady(frame: 8, now: start + .milliseconds(300)))
        XCTAssertTrue(reveal.modelsReady(frame: 48, now: start + .milliseconds(200)))
        XCTAssertFalse(reveal.ready(frame: 50, now: start + .seconds(1), opaqueSince: 48))
        XCTAssertFalse(reveal.ready(frame: 54, now: start + .milliseconds(260), opaqueSince: 48))
        XCTAssertTrue(reveal.ready(frame: 54, now: start + .milliseconds(280), opaqueSince: 48))
    }

    func testDelayedFramesDoNotConsumeTheFlight() {
        let near = Transform(translation: [0, -0.3, -0.55])
        let far = Transform(scale: .init(repeating: 1.6),
                            rotation: .init(angle: .pi / 2, axis: [1,0,0]), translation: [0, 0, -1.55])
        for (a, b) in [(near, far), (far, near)] {
            var motion = BoardFlight(start: a, end: b)
            var previous = a
            for index in 0..<100 {
                let next = motion.advance(by: index.isMultiple(of: 4) ? 0.28 : 1.0 / 90)
                XCTAssertLessThan(distance(next.translation, previous.translation), 0.09)
                XCTAssertLessThan(abs(next.scale.x - previous.scale.x), 0.05)
                XCTAssertLessThan(abs((next.rotation * previous.rotation.inverse).angle), 0.14)
                previous = next
                if index == 15 { XCTAssertFalse(motion.complete) }
            }
            XCTAssertTrue(motion.complete)
            XCTAssertEqual(previous.matrix, b.matrix)
        }
    }

    func testPerspectiveKeepsTheProjectedScaleCenteredAtHalfTime() {
        let far = Transform(translation: [0, 0, -1.4])
        let near = Transform(translation: [0, 0, -0.7])
        for (a,b) in [(far, near), (near, far)] {
            var flight = BoardFlight(start: a, end: b, distanceRatio: a.translation.z / b.translation.z)
            var pose = a
            for _ in 0..<32 { pose = flight.advance(by: 0.01) }
            let expected = (1 / a.translation.z + 1 / b.translation.z) / 2
            XCTAssertEqual(1 / pose.translation.z, expected, accuracy: 0.001)
        }
    }

    @MainActor
    func testLiftCanRecoverAChangedViewWithoutAcceptingAnUnsafePath() {
        for title in BoardTitle.allCases {
            let rig = FreeBoardRig(geometry: .init(title: title, aspect: title.newRound().view(for: 0).boardAspect))
            rig.place(head: matrix_identity_float4x4)
            let original = rig.root.transform.matrix
            var source = Transform(scale: .init(repeating: 0.46), translation: [0,0,-1.1])
            XCTAssertTrue(rig.stage(source, eye: .zero))
            XCTAssertFalse(rig.stage(source, eye: nil))
            rig.world.isEnabled = false
            XCTAssertFalse(rig.stage(source, eye: .zero))
            rig.world.isEnabled = true
            let shifted = SIMD3<Float>(0.07,0,0)
            source.translation.x += 0.01
            XCTAssertFalse(rig.aligned(with: source, eye: shifted))
            XCTAssertTrue(rig.stage(source, eye: shifted))
            XCTAssertTrue(rig.aligned(with: source, eye: shifted))
            let staged = rig.carrier.transform.matrix
            XCTAssertTrue(rig.stagedPathIsSafe(eye: shifted))
            XCTAssertTrue(rig.remainingPathIsSafe(to: Transform(), eye: shifted))
            XCTAssertFalse(rig.remainingPathIsSafe(to: Transform(), eye: rig.root.position))
            XCTAssertFalse(rig.remainingPathIsSafe(to: Transform(), eye: [0, -0.16, -0.25]))
            XCTAssertFalse(rig.stagedPathIsSafe(eye: [0,0,-0.75]))
            XCTAssertEqual(rig.carrier.transform.matrix, staged)
            XCTAssertFalse(rig.stage(source, eye: [0,0,-0.75]))
            XCTAssertEqual(rig.root.transform.matrix, original)
        }
    }

    @MainActor
    func testMeasuredWindowPosePreservesGridProjectionAcrossAllSixGames() throws {
        for title in BoardTitle.allCases {
            let geometry = FreeBoardGeometry(title: title, aspect: title.newRound().view(for: 0).boardAspect)
            let rig = FreeBoardRig(geometry: geometry)
            rig.place(head: matrix_identity_float4x4)
            let aspect = geometry.size.width / geometry.faceHeight
            for size in [CGSize(width: 720, height: 660), CGSize(width: 1220, height: 1180)] {
                let padded = Float(geometry.size.width + 2 * geometry.railPoints)
                XCTAssertEqual(geometry.gridWidth / padded, geometry.unit, accuracy: 1e-8)
                let layout = BoardWindowLayout(size: size, aspect: aspect, rim: CGFloat(geometry.rim / geometry.width))
                XCTAssertLessThanOrEqual(layout.boardWidth + 2 * layout.rail, size.width - 39.99)
                XCTAssertLessThanOrEqual(layout.boardWidth / aspect + 2 * layout.rail, layout.height + 0.01)
                XCTAssertEqual(layout.rail / layout.boardWidth, CGFloat(geometry.rim / geometry.width), accuracy: 0.0001)
            }
            let window = Transform(scale: .init(repeating: 0.38), rotation: pitch(-12), translation: [0.08,0,-1.4])
            let relative = try XCTUnwrap(rig.windowTransform(window, eye: .zero))
            let pose = Transform(matrix: rig.root.transform.matrix * relative.matrix)
            let normal = window.rotation.act([0,0,1])
            XCTAssertGreaterThan(dot(pose.rotation.act([0,0,1]), normal), 0.999)
            let rear = pose.translation - normal * ((geometry.back + FreeBoardRig.footDepth) * pose.scale.x)
            XCTAssertEqual(dot(rear - window.translation, normal), FreeBoardRig.windowClearance, accuracy: 0.0001)
            for eye: SIMD3<Float> in [.zero, [-0.14, 0.09, 0.04]] {
                let transform = try XCTUnwrap(rig.windowTransform(window, eye: eye))
                let staged = Transform(matrix: rig.root.transform.matrix * transform.matrix)
                for x: Float in [-0.5, 0, 0.5] {
                    for y: Float in [-0.5, 0, 0.5] {
                        let local = SIMD3(geometry.width * x, geometry.width * y / Float(geometry.aspect), 0)
                        let source = window.translation + window.rotation.act(local * (window.scale.x / geometry.width))
                        let point = local + SIMD3(0, 0, geometry.gridHeight)
                        let target = staged.translation + staged.rotation.act(point * staged.scale.x)
                        XCTAssertLessThan(length(normalize(source - eye) - normalize(target - eye)), 0.0001,
                                          "Projection moved for \(title) at \(x), \(y)")
                    }
                }
            }
        }
    }

    @MainActor
    func testHandoffRejectsStaleEyeAndUnfinishedMotionEvenIfWindowHasNotMoved() throws {
        for title in BoardTitle.allCases {
            let geometry = FreeBoardGeometry(title: title, aspect: title.newRound().view(for: 0).boardAspect)
            let rig = FreeBoardRig(geometry: geometry)
            rig.place(head: matrix_identity_float4x4)
            let window = Transform(scale: .init(repeating: 0.46), translation: [0, 0, -1.1])
            rig.carrier.transform = try XCTUnwrap(rig.windowTransform(window, eye: .zero))
            XCTAssertTrue(rig.aligned(with: window, eye: .zero))
            XCTAssertTrue(rig.aligned(with: window, eye: [0.001, 0, 0]))
            XCTAssertFalse(rig.aligned(with: window, eye: [0.1, 0, 0]))
            XCTAssertFalse(rig.aligned(with: window, eye: nil))
            rig.carrier.position.x += 0.02
            XCTAssertFalse(rig.aligned(with: window, eye: .zero))
        }
    }

    @MainActor
    func testLargeWindowCanLaunchASmallerBoardWithoutCrossingTheViewer() {
        let rig = FreeBoardRig(geometry: .init(title: .xiangqi, aspect: 9.6/10.6))
        rig.place(head: matrix_identity_float4x4)
        let window = Transform(scale: .init(repeating: 0.85), translation: [0,0,-1.5])
        XCTAssertNotNil(rig.windowTransform(window, eye: .zero))
        let close = Transform(scale: window.scale, translation: [0,0,-0.7])
        XCTAssertNil(rig.windowTransform(close, eye: .zero))
        // Both ends clear the eye, but the segment crosses the safety sphere.
        rig.root.position = [0.38,0,-0.40]
        let opposite = Transform(scale: .init(repeating: 0.46), translation: [-0.42,0,-0.45])
        XCTAssertNil(rig.windowTransform(opposite, eye: .zero))
    }

    func testReduceMotionStillStagesTheBoardWhenLeavingTheWindow() {
        XCTAssertEqual(FreeBoardEntry(placed: false, fromWindow: true, reduceMotion: true), .stationary)
        XCTAssertEqual(FreeBoardEntry(placed: false, fromWindow: true, reduceMotion: false), .animated)
        for reduced in [true, false] {
            XCTAssertEqual(FreeBoardEntry(placed: false, fromWindow: false, reduceMotion: reduced), .direct)
            XCTAssertEqual(FreeBoardEntry(placed: true, fromWindow: true, reduceMotion: reduced), .direct)
        }
    }

    @MainActor
    func testStationaryCutKeepsEachGamesTabletopPose() {
        for title in BoardTitle.allCases {
            let geometry = FreeBoardGeometry(title: title, aspect: title.newRound().view(for: 0).boardAspect)
            let rig = FreeBoardRig(geometry: geometry)
            rig.place(head: matrix_identity_float4x4)
            rig.root.position.x += 0.08
            let tabletop = rig.root.transform.matrix
            let window = Transform(scale: .init(repeating: 0.46), translation: [0, 0, -1.1])
            XCTAssertTrue(rig.stage(window, eye: .zero), "\(title)")
            XCTAssertNotEqual(rig.carrier.transform.matrix, matrix_identity_float4x4)
            rig.finishTransfer()
            XCTAssertEqual(rig.root.transform.matrix, tabletop)
            XCTAssertEqual(rig.carrier.transform.matrix, matrix_identity_float4x4)
            XCTAssertTrue(rig.carrier.isEnabled)
        }
    }

    @MainActor
    func testBlockedAnimatedEntryRechecksRestoredZoomBeforeStationaryFallback() async throws {
        let board = FreeBoardGeometry(title: .xiangqi, aspect: 9.6 / 10.6)
        let rig = FreeBoardRig(geometry: board)
        rig.place(head: matrix_identity_float4x4)
        let start = rig.root.transform
        let close = Transform(scale: .init(repeating: 0.85), translation: [0, 0, -0.70])
        let cases: [(zoom: Float, depth: Float, needsReset: Bool)] = [(1.99, 1.16, true), (1.18, 0.63, false)]
        for (zoom, depth, needsReset) in cases {
            var saved = start
            saved.scale = .init(repeating: zoom)
            saved.translation.z = -depth
            let pose = FreeBoardPose(geometry: board, origin: start, current: saved)
            XCTAssertNotNil(pose.restored(for: board, origin: start, eye: .zero))
            rig.carrier.isEnabled = false
            rig.place(head: matrix_identity_float4x4, returning: pose)
            let adjusted = rig.root.transform
            XCTAssertNil(rig.windowTransform(close, eye: .zero))
            XCTAssertEqual(length(adjusted.translation) > 1.25, needsReset)
            let staged = await rig.prepareWindowEntry(.animated, restoring: true) { close }
            XCTAssertFalse(staged)
            XCTAssertFalse(rig.carrier.isEnabled)
            let expected = needsReset ? start : adjusted
            XCTAssertLessThan(distance(rig.root.position, expected.translation), 0.001)
            XCTAssertEqual(rig.root.scale.x, expected.scale.x, accuracy: 0.001)
            let fallback = try XCTUnwrap(rig.savedPose)
            XCTAssertNotNil(fallback.restored(for: board, origin: start, eye: .zero))
        }
    }

    @MainActor
    func testStationaryRestoreRechecksThePositionAfterMakingRoomForControls() throws {
        let board = FreeBoardGeometry(title: .xiangqi, aspect: 9.6 / 10.6)
        let rig = FreeBoardRig(geometry: board)
        rig.place(head: matrix_identity_float4x4)
        let start = rig.root.transform
        var large = start
        large.scale = .init(repeating: 1.99)
        large.translation = [0, -0.34, -1.16]
        let pose = FreeBoardPose(geometry: board, origin: start, current: large)
        XCTAssertNotNil(pose.restored(for: board, origin: start, eye: .zero))
        rig.place(head: matrix_identity_float4x4, returning: pose)
        XCTAssertGreaterThan(length(rig.root.position), 1.25)
        rig.validateStationaryRestore()
        XCTAssertLessThan(distance(rig.root.position, start.translation), 0.001)

        var safe = start
        safe.translation.x += 0.11
        safe.scale = .init(repeating: 1.18)
        rig.place(head: matrix_identity_float4x4,
                  returning: FreeBoardPose(geometry: board, origin: start, current: safe))
        let adjusted = safe.translation + rig.stripClearance(for: safe, eye: .zero)
        XCTAssertGreaterThan(distance(adjusted, safe.translation), 0.01)
        rig.validateStationaryRestore()
        XCTAssertLessThan(distance(rig.root.position, adjusted), 0.001)
        XCTAssertEqual(rig.root.scale.x, 1.18, accuracy: 0.001)
    }

    @MainActor
    func testStationaryFallbackRestartsAtTheTabletopAfterPartialStaging() async {
        let rig = FreeBoardRig(geometry: .init(title: .go, aspect: 1))
        rig.place(head: matrix_identity_float4x4)
        let tabletop = rig.root.transform.matrix
        let window = Transform(scale: .init(repeating: 0.46), translation: [0, 0, -1.1])
        XCTAssertTrue(rig.stage(window, eye: .zero))
        rig.carrier.isEnabled = true
        var retired = false
        let success = await rig.revealInPlace {
            XCTAssertEqual(rig.carrier.position, .zero)
            XCTAssertGreaterThan(rig.carrier.scale.x, 0)
            XCTAssertLessThan(rig.carrier.scale.x, 0.001)
            XCTAssertNil(rig.carrier.components[OpacityComponent.self])
            XCTAssertEqual(rig.root.transform.matrix, tabletop)
            XCTAssertFalse(retired)
            return true
        } retireWindow: {
            XCTAssertEqual(rig.carrier.transform.matrix, matrix_identity_float4x4)
            retired = true
        }
        XCTAssertTrue(success && retired)
        XCTAssertEqual(rig.root.transform.matrix, tabletop)
    }

    @MainActor
    func testFallbackCancellationNeverRetiresTheWindowOrLeaksTheWarmupScale() async {
        let rig = FreeBoardRig(geometry: .init(title: .chess, aspect: 1))
        let swap = Task { @MainActor in
            await rig.revealInPlace {
                XCTAssertTrue(rig.carrier.isEnabled)
                XCTAssertLessThan(rig.carrier.scale.x, 0.001)
                withUnsafeCurrentTask { $0?.cancel() }
                return true
            } retireWindow: {
                XCTFail("A cancelled switch must keep the window")
            }
        }
        let success = await swap.value
        XCTAssertFalse(success)
        XCTAssertFalse(rig.carrier.isEnabled)
        XCTAssertEqual(rig.carrier.transform.matrix, matrix_identity_float4x4)
        XCTAssertNil(rig.carrier.components[OpacityComponent.self])
    }

    @MainActor
    func testStationaryHandoffRetainsWindowUntilTheBoardIsFullSize() async {
        let rig = FreeBoardRig(geometry: .init(title: .xiangqi, aspect: 9.6/10.6))
        rig.carrier.isEnabled = false
        var windowVisible = true
        let success = await rig.revealInPlace {
            XCTAssertTrue(windowVisible)
            XCTAssertTrue(rig.carrier.isEnabled)
            XCTAssertNil(rig.carrier.components[OpacityComponent.self])
            XCTAssertLessThan(rig.carrier.scale.x, 0.001)
            await Task.yield()
            XCTAssertTrue(windowVisible)
            return true
        } retireWindow: {
            XCTAssertTrue(rig.carrier.isEnabled)
            XCTAssertEqual(rig.carrier.transform.matrix, matrix_identity_float4x4)
            XCTAssertNil(rig.carrier.components[OpacityComponent.self])
            windowVisible = false
        }
        XCTAssertTrue(success)
        XCTAssertFalse(windowVisible)
    }

    @MainActor
    func testStationaryHandoffAbortsWithoutHidingTheWindow() async {
        let rig = FreeBoardRig(geometry: .init(title: .xiangqi, aspect: 9.6/10.6))
        for cancelled in [false, true] {
            let swap = Task { @MainActor in
                await rig.revealInPlace {
                    if cancelled { withUnsafeCurrentTask { $0?.cancel() } }
                    return cancelled // Either cancelled after readiness or timed out.
                } retireWindow: {
                    XCTFail("The original board must remain visible")
                }
            }
            let success = await swap.value
            XCTAssertFalse(success)
            XCTAssertFalse(rig.carrier.isEnabled)
            XCTAssertEqual(rig.carrier.transform.matrix, matrix_identity_float4x4)
            XCTAssertNil(rig.carrier.components[OpacityComponent.self])
        }
    }

    @MainActor
    func testTransferRequiresFreshClearViewOfTheBoard() {
        let rig = FreeBoardRig(geometry: .init(title: .xiangqi, aspect: 9.6/10.6))
        rig.place(head: matrix_identity_float4x4)
        rig.root.transform = Transform(translation: [0,0,-0.63])
        let window = Transform(scale: .init(repeating: 0.46), translation: [0,0,-1.5])
        XCTAssertNotNil(rig.windowTransform(window, eye: .zero))
        XCTAssertNil(rig.windowTransform(window, eye: nil))
        // The wearer has walked around the upright board to face the window.
        XCTAssertNil(rig.windowTransform(window, eye: [0,0,-0.75]))
        // The centre is still ahead, but the viewer is inside the safety margin.
        XCTAssertNil(rig.windowTransform(window, eye: [0,0,-0.28]))
        rig.root.position.z = -0.45
        XCTAssertNil(rig.windowTransform(window, eye: [0,0,-0.75]))
    }

    @MainActor
    func testTransferUsesWindowWithoutReplacingPlacement() throws {
        let rig = FreeBoardRig(geometry: .init(title: .go, aspect: 1))
        rig.place(head: matrix_identity_float4x4)
        rig.root.position.x += 0.1
        rig.root.scale = .init(repeating: 1.2)
        let before = rig.root.transform
        let relative = try XCTUnwrap(rig.windowTransform(Transform(scale: .init(repeating: 0.46), translation: [0,0,-1.1]), eye: .zero))
        let upright = Transform(matrix: before.matrix * relative.matrix)
        let rear = upright.translation.z - (rig.geometry.back + FreeBoardRig.footDepth) * upright.scale.z
        XCTAssertEqual(rear, -1.1 + FreeBoardRig.windowClearance, accuracy: 0.0001)
        XCTAssertEqual(upright.rotation.act([0,1,0]).y, 1, accuracy: 0.001)
        XCTAssertNil(rig.windowTransform(Transform(translation: [0,0,1]), eye: .zero))
        XCTAssertNil(rig.windowTransform(nil, eye: .zero))
        rig.carrier.transform = relative
        XCTAssertNotNil(rig.savedPose)
        rig.finishTransfer()
        XCTAssertEqual(rig.root.transform.matrix, before.matrix)
        XCTAssertEqual(rig.carrier.transform.matrix, matrix_identity_float4x4)
    }

    private func pitch(_ degrees: Float) -> simd_quatf {
        simd_quatf(angle: degrees * .pi / 180, axis: [1,0,0])
    }

    @MainActor
    func testAllSixBoardsStandAndLieFlatInPlace() {
        for title in BoardTitle.allCases {
            let rig = FreeBoardRig(geometry: .init(title: title, aspect: title.newRound().view(for: 0).boardAspect))
            let yaw = simd_quatf(angle: 1.17, axis: [0,1,0])
            let center = SIMD3<Float>(2, -0.5, -1.6)
            let scale = SIMD3<Float>(repeating: 1.6)
            rig.root.isEnabled = true
            rig.root.transform = Transform(scale: scale, rotation: yaw * pitch(-46), translation: center)
            for orientation in [BoardAlignment.horizontal, .vertical, .vertical, .horizontal] {
                rig.placement.align(rig.root, to: orientation, animated: false)
                let target = orientation == .horizontal ? yaw * pitch(-90) : yaw
                XCTAssertEqual(abs(simd_dot(target.vector, rig.root.orientation.vector)), 1, accuracy: 0.0001)
                XCTAssertEqual(rig.root.position, center)
                XCTAssertLessThan(simd_distance(rig.root.scale, scale), 0.0001)
            }
            XCTAssertTrue(rig.grips.parent === rig.placement.content)
            XCTAssertTrue(rig.underside.parent === rig.placement.content)
            XCTAssertTrue(rig.placement.ready.children.allSatisfy { !$0.components.has(InputTargetComponent.self) })
        }
    }

    func testAlignmentRetainsIntentionalAnglesAndNeverFlipsTheBack() {
        for angle: Float in [-165, -108, -66, -45, -14, 12, 75, 90] {
            let raw = pitch(angle)
            let result = BoardAlignment.assisted(raw)
            XCTAssertFalse(result.aligned)
            XCTAssertEqual(result.rotation.vector, raw.vector)
        }
        // The reverse face also approaches vertical at -180°. Align
        // without turning the board back toward the player.
        let reverse = BoardAlignment.assisted(pitch(-177))
        XCTAssertTrue(reverse.aligned)
        XCTAssertEqual(reverse.rotation.act([0,0,1]).z, -1, accuracy: 0.0001)
        XCTAssertEqual(reverse.rotation.act([0,1,0]).y, -1, accuracy: 0.0001)
        let roll = simd_quatf(angle: .pi / 2, axis: [0,0,1])
        let sideways = BoardAlignment.assisted(roll)
        XCTAssertTrue(sideways.aligned)
        XCTAssertEqual(abs(simd_dot(sideways.rotation.vector, roll.vector)), 1, accuracy: 0.0001)
        for command in [BoardAlignment.horizontal, .vertical] {
            let result = command.orientation(from: roll)
            XCTAssertEqual(simd_length(result.vector), 1, accuracy: 0.0001)
        }
    }

    func testGentleApproachAndDepartureOnBothSidesOfLevelAndUpright() {
        for target: Float in [-180, -90, 0] {
            for direction: Float in [-1, 1] {
                let close = BoardAlignment.assisted(pitch(target + 4 * direction))
                XCTAssertTrue(close.aligned)
                XCTAssertEqual(abs(simd_dot(close.rotation.vector, pitch(target).vector)), 1, accuracy: 0.0001)
                let outer = BoardAlignment.assisted(pitch(target + 8 * direction))
                XCTAssertFalse(outer.aligned)
                let eased = abs(simd_dot(outer.rotation.vector, pitch(target).vector))
                XCTAssertEqual(eased, cos(2 * Float.pi / 180), accuracy: 0.00001)
                let far = pitch(target + 12 * direction)
                XCTAssertEqual(BoardAlignment.assisted(far).rotation.vector, far.vector)
            }
        }
    }

    @MainActor
    func testAssistedRotationFollowsTheGripAndCommitsTheVisibleAngle() {
        let yaw = simd_quatf(angle: -1.32, axis: [0,1,0])
        for title in BoardTitle.allCases {
            let rig = FreeBoardRig(geometry: .init(title: title, aspect: title.newRound().view(for: 0).boardAspect))
            let board = rig.root, placement = rig.placement
            for target: Float in [-90, 0] {
                board.orientation = yaw * pitch(-34)
                placement.begin(board)
                board.orientation = yaw * pitch(target + 3)
                placement.update(board)
                XCTAssertTrue(placement.ready.isEnabled)
                let shown = placement.content.orientation(relativeTo: rig.world)
                XCTAssertEqual(abs(simd_dot(shown.vector, (yaw * pitch(target)).vector)), 1, accuracy: 0.0001)
                board.orientation = yaw * pitch(-45)
                placement.update(board)
                XCTAssertFalse(placement.ready.isEnabled)
                board.orientation = yaw * pitch(target - 3)
                placement.release(cancelled: false)
                board.position = [1,-1,2]
                board.scale = SIMD3(repeating: 1.35)
                placement.end(board)
                XCTAssertFalse(placement.ready.isEnabled)
                XCTAssertFalse(placement.holding)
                XCTAssertEqual(board.position, [1,-1,2])
                XCTAssertEqual(board.scale.x, 1.35, accuracy: 0.0001)
                XCTAssertEqual(abs(simd_dot(board.orientation.vector, shown.vector)), 1, accuracy: 0.0001)
                XCTAssertEqual(placement.content.orientation.real, 1, accuracy: 0.0001)
            }
        }
    }

    @MainActor
    func testNoCorrectionForTranslationResizeCancellationOrDisabledAssist() {
        let rig = FreeBoardRig(geometry: .init(title: .go, aspect: 1))
        let board = rig.root, placement = rig.placement
        for mode in ["translate", "cancel", "off", "lostGrip"] {
            board.orientation = pitch(mode == "translate" ? -86 : -40)
            placement.begin(board, automatic: mode != "off")
            board.position.x += 0.1
            board.scale = SIMD3(repeating: 1.5)
            board.orientation = pitch(-86)
            placement.update(board)
            XCTAssertEqual(placement.ready.isEnabled, mode == "cancel" || mode == "lostGrip")
            if mode != "lostGrip" { placement.release(cancelled: mode == "cancel") }
            placement.end(board)
            XCTAssertFalse(placement.ready.isEnabled)
            XCTAssertEqual(abs(simd_dot(board.orientation.vector, pitch(-86).vector)), 1, accuracy: 0.0001)
            XCTAssertEqual(placement.content.orientation.real, 1, accuracy: 0.0001)
        }
    }

    @MainActor
    func testLockAndActiveManipulationPreventManualRealignment() {
        let rig = FreeBoardRig(geometry: .init(title: .go, aspect: 1))
        rig.place(head: matrix_identity_float4x4)
        let board = rig.root, placement = rig.placement
        placement.begin(board)
        placement.align(board, to: .vertical, animated: false)
        XCTAssertEqual(board.orientation.act([0,0,1]).y, 1, accuracy: 0.001)
        rig.lock(true)
        XCTAssertFalse(placement.holding)
        placement.align(board, to: .vertical, animated: false)
        XCTAssertEqual(board.orientation.act([0,0,1]).y, 1, accuracy: 0.001)
        rig.lock(false)
        placement.align(board, to: .vertical, animated: false)
        XCTAssertEqual(board.orientation.act([0,0,1]).z, 1, accuracy: 0.001)
    }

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
            XCTAssertTrue(box.isAuthored, title.rawValue)
            for name in ["Case", "Lid"] {
                let part = try XCTUnwrap(box.base.findEntity(named: name))
                XCTAssertNotNil(part.components[InputTargetComponent.self])
                XCTAssertEqual(part.components[CollisionComponent.self]?.shapes.count, 1)
                XCTAssertNotNil(part.components[HoverEffectComponent.self])
            }
            XCTAssertNil(box.contents.components[HoverEffectComponent.self])
            XCTAssertNil(display.root.components[CollisionComponent.self])
            if box.isAuthored {
                let open = box.hinge.visualBounds(relativeTo: box.base)
                XCTAssertGreaterThan(open.max.z, 0.73, title.rawValue)
                XCTAssertLessThan(open.max.z, 0.79, title.rawValue)
                box.setOpen(false, animated: false)
                let closed = box.hinge.visualBounds(relativeTo: box.base)
                XCTAssertLessThan(closed.max.z, 0.31, title.rawValue)
                XCTAssertLessThan(closed.min.y, -0.28, title.rawValue)
            }
            XCTAssertFalse(box.contents.children.isEmpty)
            XCTAssertEqual(display.root.children.count, 1)
            box.setOpen(false, animated: false)
            let bounds = box.contents.visualBounds(relativeTo: box.base)
            XCTAssertLessThanOrEqual(bounds.max.x, 0.46, title.rawValue)
            XCTAssertGreaterThanOrEqual(bounds.min.x, -0.46, title.rawValue)
            XCTAssertLessThanOrEqual(bounds.max.y, 0.225 + 1e-6, title.rawValue)
            XCTAssertGreaterThanOrEqual(bounds.min.y, -0.225 - 1e-6, title.rawValue)
            XCTAssertLessThanOrEqual(bounds.max.z, 0.255, title.rawValue)
            XCTAssertGreaterThanOrEqual(bounds.min.z, 0.046, title.rawValue)
        }
        XCTAssertNotNil(YashiTokenIcon.bowl)
        let icons = ["XiangqiPair", "AtelierLightN", "AtelierBlock0", "AtelierBlock1", "AtelierSlate"]
        for key in icons + (0..<6).map({ "AtelierMarble" + String($0) }) {
            XCTAssertNotNil(UIImage(named: key), key)
        }
    }

    @MainActor
    func testAuthoredCasesKeepTheirMapsAndIndependentHinges() async throws {
        func mapped(_ entity: Entity) -> Bool {
            if let model = entity.components[ModelComponent.self] {
                return !model.materials.isEmpty && model.materials.allSatisfy {
                    ($0 as? PhysicallyBasedMaterial)?.baseColor.texture != nil
                }
            }
            return entity.children.contains { mapped($0) }
        }

        let left = YashiDisplay()
        let right = YashiDisplay()
        for game in BoardTitle.allCases {
            await left.show(game, locale: Locale(identifier: "zh-Hans"), animate: false)
            await right.show(game, locale: Locale(identifier: "en"), animate: false)
            let first = try XCTUnwrap(left.current)
            let second = try XCTUnwrap(right.current)
            let parts = ["Case", "Lid", "Set"] + (game == .chess ? ["Upper"] : [])
            for part in parts {
                let mesh = try XCTUnwrap(first.base.findEntity(named: part))
                XCTAssertTrue(mapped(mesh), part)
                XCTAssertFalse(mesh === second.base.findEntity(named: part))
            }
            first.setOpen(false, animated: false)
            XCTAssertEqual(first.hinge.orientation.angle, 0, accuracy: 0.001)
            XCTAssertGreaterThan(abs(second.hinge.orientation.angle), 1.5)
        }
    }

    @MainActor
    func testStudioLightOnlyIlluminatesTheDisplayPieces() async throws {
        func receivers(_ entity: Entity) -> [Entity] {
            var result = entity.components[ImageBasedLightReceiverComponent.self] == nil ? [] : [entity]
            for child in entity.children { result += receivers(child) }
            return result
        }
        let display = YashiDisplay()
        for title in BoardTitle.allCases {
            await display.show(title, locale: Locale(identifier: "en"), animate: false)
            let box = try XCTUnwrap(display.current)
            let lit = receivers(box.base)
            // RealityKit may wrap the imported mesh in a named transform.
            let group = try XCTUnwrap(box.base.findEntity(named: title == .chess ? "Upper" : "Set"))
            XCTAssertEqual(lit.count, 1)
            let target = try XCTUnwrap(receivers(group).first, title.rawValue)
            XCTAssertTrue(lit.first === target)
            let model = try XCTUnwrap(target.components[ModelComponent.self])
            let finish = switch title {
            case .go, .gomoku: "Obsidian"
            case .chess: "Blackwood"
            case .xiangqi: "Pearwood"
            case .star: "Agate0"
            case .junqi: "Vermilion"
            }
            XCTAssertTrue(model.materials.contains {
                ($0 as? PhysicallyBasedMaterial)?.name?.hasSuffix(finish) == true
            })
            let receiver = try XCTUnwrap(target.components[ImageBasedLightReceiverComponent.self])
            let source = receiver.imageBasedLight
            XCTAssertTrue(source.parent === box.base)
            let light = try XCTUnwrap(source.components[ImageBasedLightComponent.self])
            XCTAssertFalse(light.inheritsRotation)
            XCTAssertEqual(light.intensityExponent, title == .chess ? 1.23 : 0.82, accuracy: 0.001)
            let ambient = try XCTUnwrap(target.components[EnvironmentLightingConfigurationComponent.self])
            XCTAssertEqual(ambient.environmentLightingWeight, 0.055, accuracy: 0.001)
        }
    }

    @MainActor
    func testCompleteChessSetMovesOnlyTheUpperTrayWithTheLid() async throws {
        let display = YashiDisplay()
        await display.show(.chess, locale: Locale(identifier: "zh-Hans"), animate: false)
        let box = try XCTUnwrap(display.current)
        let upper = try XCTUnwrap(box.hinge.findEntity(named: "Upper"))
        let lower = try XCTUnwrap(box.contents.findEntity(named: "Set"))
        let upperOpen = upper.visualBounds(relativeTo: box.base)
        let lowerOpen = lower.visualBounds(relativeTo: box.base)
        XCTAssertGreaterThan(upperOpen.min.z, lowerOpen.max.z)
        XCTAssertGreaterThan(upperOpen.extents.x, 0.77)
        XCTAssertGreaterThan(lowerOpen.extents.x, 0.77)
        box.setOpen(false, animated: false)
        let closed = upper.visualBounds(relativeTo: box.base)
        XCTAssertLessThan(closed.max.z, 0.26)
        XCTAssertGreaterThan(closed.min.z, lowerOpen.max.z)
        XCTAssertEqual(lowerOpen.center, lower.visualBounds(relativeTo: box.base).center)
        box.setOpen(true, animated: false)
        XCTAssertEqual(upperOpen.center, upper.visualBounds(relativeTo: box.base).center)
    }

    @MainActor
    func testXiangqiFocusStaysOnEachIntersectionFromEitherSeat() {
        for flipped in [false, true] {
            let grid = BoardGrid(rows: 10, columns: 9, style: .intersections,
                                 size: CGSize(width: 960, height: 1060), flipped: flipped)
            for index in 0..<90 {
                let point = BoardPoint(row: index / 9, column: index % 9)
                let hit = grid.hitTarget(point)
                let intersection = grid.center(point)
                for occupied in [true, false] {
                    let marker = XiangqiFocus(grid: grid, point: point, occupied: occupied, legal: true)
                    XCTAssertEqual(hit.minX + marker.center.x, intersection.x, accuracy: 0.001)
                    XCTAssertEqual(hit.minY + marker.center.y, intersection.y, accuracy: 0.001)
                    XCTAssertEqual(hit.minX + marker.activation.x * hit.width, intersection.x, accuracy: 0.001)
                    XCTAssertEqual(hit.minY + marker.activation.y * hit.height, intersection.y, accuracy: 0.001)
                    XCTAssertEqual(marker.diameter, occupied ? 96 : 52, accuracy: 0.001)
                    XCTAssertEqual(marker.capture, occupied)
                }
            }
        }
    }

    func testFreeBoardAimStaysOnItsIntersectionAtObliqueAngles() {
        for (title, n) in [(BoardTitle.go, 9), (.go, 13), (.go, 19), (.gomoku, 15)] {
            let geometry = FreeBoardGeometry(title: title, aspect: 1)
            let grid = BoardGrid(rows: n, columns: n, style: .intersections, size: geometry.size)
            // A ray through each crossing should resolve to the same row
            // on the play plane, even from a low seat at the far edge.
            let height = CGFloat(geometry.playHeight - geometry.gridHeight) / CGFloat(geometry.unit)
            let eye = CGPoint(x: geometry.size.width / 2, y: geometry.size.height / 2 + 0.63 / CGFloat(geometry.unit))
            let fraction = height / (0.24 / CGFloat(geometry.unit))
            for i in 0..<(n * n) {
                let point = BoardPoint(row: i / n, column: i % n)
                let aim = grid.center(point)
                let hit = CGPoint(x: aim.x + (eye.x - aim.x) * fraction, y: aim.y + (eye.y - aim.y) * fraction)
                XCTAssertEqual(grid.hitTest(hit), point)
                XCTAssertLessThan(abs(aim.y - hit.y), grid.step * 0.05)
            }
        }
    }

    @MainActor
    func testDelayedTrackingLevelsBoardWithoutOverwritingAUserMove() async {
        let rig = FreeBoardRig(geometry: .init(title: .xiangqi, aspect: 9.6/10.6))
        let pose = Transform(rotation: simd_quatf(angle: -.pi * 35/180, axis: [1,0,0]),
                             translation: [1,1.35,0]).matrix
        await rig.placeWhenReady { nil }
        XCTAssertFalse(rig.root.isEnabled)
        var attempts = 0
        await rig.placeWhenReady {
            attempts += 1
            return attempts == 1 ? nil : attempts == 2 ? matrix_identity_float4x4 : pose
        }
        XCTAssertTrue(rig.root.isEnabled)
        XCTAssertEqual(attempts, 3)
        XCTAssertTrue(rig.root.parent === rig.world)
        XCTAssertEqual(rig.root.position.y, 1.01, accuracy: 0.001)
        XCTAssertEqual(rig.root.position.z, -0.63, accuracy: 0.001)
        XCTAssertEqual(rig.root.orientation.act([0,0,1]).y, 1, accuracy: 0.001)
        await rig.placeWhenReady {
            rig.root.position.x = 2
            return pose
        }
        XCTAssertEqual(rig.root.position.x, 2)
        await rig.placeWhenReady { nil }
        XCTAssertTrue(rig.root.isEnabled)
        XCTAssertEqual(rig.root.position.x, 2)
        rig.placement.begin(rig.root)
        await rig.placeWhenReady { pose }
        XCTAssertEqual(rig.root.position.x, 2)
        rig.placement.cancel()
    }

    @MainActor
    func testScoringKeepsDeadGroupsOnTheSamePlaneAsLiveNeighbors() throws {
        for size in GoSize.allCases {
            let n = size.rawValue
            let far = n / 2
            var go = GoGame(size: size)
            for move in [GoMove.place(far), .place(far+n), .pass, .pass, .mark(far)] {
                let turn = try XCTUnwrap(go.turn)
                XCTAssertTrue(go.play(move, by: turn))
            }
            let grid = BoardGrid(rows: n, columns: n, style: .intersections, size: CGSize(width: 1080, height: 1080))
            let pieces = YashiPositions.go(go, grid: grid, showingDead: true)
            XCTAssertEqual(pieces.map(\.ghost), [true, false])
            XCTAssertEqual(pieces.first?.center, grid.center(.init(row: 0, column: far)))
            XCTAssertGreaterThan(YashiPiece.goScoringHeight, 0.01 + 0.93 * 23.6 / 50)
            XCTAssertTrue(go.play(.mark(far), by: .black))
            XCTAssertTrue(go.dead.isEmpty)
            XCTAssertEqual(YashiPositions.go(go, grid: grid, showingDead: true).map(\.ghost), [false, false])
        }
    }

    @MainActor
    private func projected(_ target: CGPoint, on geometry: FreeBoardGeometry, height: CGFloat,
                           extraReach: Float = 0) -> CGPoint {
        let rig = FreeBoardRig(geometry: geometry)
        rig.place(head: matrix_identity_float4x4)
        rig.root.position.z -= extraReach
        let eye = rig.root.convert(position: .zero, from: rig.world)
        let fraction = height * CGFloat(geometry.unit / (eye.z - geometry.playHeight))
        let x = geometry.size.width / 2 + CGFloat(eye.x / geometry.unit)
        let y = geometry.size.height / 2 - CGFloat(eye.y / geometry.unit)
        return CGPoint(x: target.x + (x - target.x) * fraction, y: target.y + (y - target.y) * fraction)
    }

    @MainActor
    func testRaisedPiecesDoNotInterceptSightLinesToAdjacentLandings() {
        let board = FreeBoardGeometry(title: .xiangqi, aspect: 9.6/10.6)
        let grid = BoardGrid(rows: 10, columns: 9, style: .intersections, size: board.size)
        let destination = grid.center(.init(row: 0, column: 3))
        let hit = projected(destination, on: board, height: grid.step * YashiPiece.diskHitHeight)
        XCTAssertFalse(grid.hitTarget(.init(row: 1, column: 3)).contains(hit))

        let star = FreeBoardGeometry(title: .star, aspect: 0.875)
        let holes = StarBoard(size: star.size, clockwiseSteps: 0)
        let game = StarGame()
        var checked = 0
        for source in StarPoint.all where game.piece(at: source) == game.turn {
            let center = holes.center(source)
            for point in game.legalDestinations(after: [source]) {
                let p = projected(holes.center(point), on: star, height: holes.step * YashiPiece.marbleHitHeight)
                XCTAssertGreaterThan(hypot(p.x - center.x, p.y - center.y), holes.step / 2)
                checked += 1
            }
        }
        XCTAssertGreaterThan(checked, 0)
    }

    @MainActor
    func testFlippedJunqiTileClearsCampAndReturnSquare() {
        let geometry = FreeBoardGeometry(title: .junqi, aspect: 0.76)
        let ranks: [JunqiRank] = [
            .mine, .flag, .army, .mine, .company, .division, .regiment, .mine, .platoon, .engineer,
            .bomb, .commander, .brigade, .battalion, .engineer, .platoon, .bomb, .brigade, .division,
            .company, .engineer, .regiment, .battalion, .company, .platoon
        ]
        func check(_ game: JunqiGame, _ from: Int, _ to: Int, extraReach: Float) {
            let view = game.view(for: 0)
            let display = JunqiDisplay(view: view, pick: JunqiPick(origin: from), canAct: true)
            XCTAssertEqual(display.action(at: to), .play(.move(from: from, to: to)))
            XCTAssertNil(display.pieces[to])
            for flipped in [false, true] {
                let grid = JunqiGrid(board: view.board, size: geometry.size,
                                     rotation: view.board.displayRotation(viewer: 0, flipped: flipped))
                let ray = projected(grid.center(to), on: geometry, height: grid.height * YashiPiece.tileHitHeight,
                                    extraReach: extraReach)
                XCTAssertEqual(grid.hitTest(ray), to)
            }
        }
        for variant in [JunqiVariant.open, .hidden] {
            var game = JunqiGame(variant: variant, startingSeat: 0)
            for seat in 0...1 { XCTAssertTrue(game.play(.deploy(ranks), by: seat)) }
            check(game, 41, 46, extraReach: 0.11)
            XCTAssertTrue(game.play(.move(from: 53, to: 48), by: 0))
            XCTAssertTrue(game.play(.move(from: 6, to: 11), by: 1))
            check(game, 48, 53, extraReach: 0)
        }
    }

    @MainActor
    func testEachCampSealFitsTheWalnutAndClearsThePlayingHolesAtEverySeat() {
        let size = FreeBoardGeometry(title: .star, aspect: 0.875).size
        for rotation in 0..<6 {
            let grid = StarBoard(size: size, clockwiseSteps: rotation)
            let face = StarSurface(grid: grid, orientation: rotation, game: StarGame(), showsCampNumbers: true)
            for camp in 0..<6 {
                let center = face.marker(camp, size: size)
                let clearance = min(center.x, size.width - center.x, center.y, size.height - center.y)
                XCTAssertGreaterThan(clearance, grid.step * 0.60, "Seal radius is 0.47 cells")
                var nearest = CGFloat.infinity
                var neighbor = CGFloat.infinity
                for hole in StarPoint.all {
                    let point = grid.center(hole)
                    let d = hypot(center.x - point.x, center.y - point.y)
                    XCTAssertGreaterThan(d, grid.step)
                    if let owner = StarGame.camp(at: hole) {
                        if owner == camp { nearest = min(nearest, d) }
                        else { neighbor = min(neighbor, d) }
                    }
                }
                XCTAssertLessThan(nearest + grid.step * 0.15, neighbor, "Seal must identify its own camp")

            }
        }
    }

    @MainActor
    func testMarbleSymbolsFollowEverySeatRotationAndRaisedPiece() throws {
        let geometry = FreeBoardGeometry(title: .star, aspect: 0.875)
        let plane = geometry.playHeight / geometry.unit
        XCTAssertEqual(try XCTUnwrap(YashiMarbleInk.materials).count, 6)
        for n in StarGame.supportedSeatCounts {
            let game = try XCTUnwrap(StarGame(seatCount: n))
            let origin = try XCTUnwrap(StarPoint.all.first { game.piece(at: $0) == game.turn })
            for rotation in 0..<6 {
                let grid = StarBoard(size: geometry.size, clockwiseSteps: rotation)
                let pieces = YashiPositions.star(game, grid: grid, path: [origin])
                let stamps = YashiMarbleInk.transforms(pieces, in: geometry.size, planeHeight: plane)
                let window = YashiMarbleInk.transforms(pieces, in: geometry.size, planeHeight: 0)
                XCTAssertEqual(window.count, n)
                for (seat, placements) in stamps {
                    let upright = try XCTUnwrap(window[seat])
                    XCTAssertEqual(upright.count, placements.count)
                    for (a, b) in zip(upright, placements) {
                        XCTAssertEqual(a.translation.x, b.translation.x)
                        XCTAssertEqual(a.translation.y, b.translation.y)
                        XCTAssertEqual(a.translation.z + plane, b.translation.z, accuracy: 0.0001)
                    }
                }
                XCTAssertEqual(stamps.count, n)
                for (seat, placements) in stamps {
                    XCTAssertEqual(placements.count, 10)
                    for stamp in placements {
                        let center = CGPoint(x: CGFloat(stamp.translation.x) + geometry.size.width / 2,
                                             y: geometry.size.height / 2 - CGFloat(stamp.translation.y))
                        let point = try XCTUnwrap(grid.hitTest(center))
                        XCTAssertEqual(game.piece(at: point), seat)
                        let height = plane + Float(grid.step * (point == origin ? 0.81 : 0.70))
                        XCTAssertEqual(stamp.translation.z, height, accuracy: 0.0001)
                    }
                }
                if rotation == 0 {
                    let models = YashiMarbleInk.batches(pieces, in: geometry.size, planeHeight: plane)
                    XCTAssertEqual(models.count, n)
                    for model in models {
                        XCTAssertNil(model.components[InputTargetComponent.self])
                        XCTAssertNil(model.components[CollisionComponent.self])
                        XCTAssertTrue(model.components[MeshInstancesComponent.self] != nil || model.children.count == 10)
                    }
                }
            }
        }
    }

    @MainActor
    func testEveryStarRotationClearsOtherMarblesAfterTwoMoves() throws {
        let geometry = FreeBoardGeometry(title: .star, aspect: 0.875)
        var game = StarGame()
        let start = try XCTUnwrap(StarPoint(q: -4, r: 5))
        let neighbor = try XCTUnwrap(StarPoint(q: -3, r: 4))
        let reply = try [XCTUnwrap(StarPoint(q: 4, r: -5)), XCTUnwrap(StarPoint(q: 3, r: -4))]
        XCTAssertTrue(game.play(StarMove(path: [start, neighbor]), by: 0))
        XCTAssertTrue(game.play(StarMove(path: reply), by: 1))
        let source = try XCTUnwrap(StarPoint(q: -3, r: 5))
        XCTAssertTrue(game.legalDestinations(after: [source]).contains(start))
        let friendly = StarPoint.all.filter { game.piece(at: $0) == game.turn }
        for rotation in 0..<6 {
            let grid = StarBoard(size: geometry.size, clockwiseSteps: rotation)
            for point in game.legalDestinations(after: [source]) {
                let ray = projected(grid.center(point), on: geometry, height: grid.step * YashiPiece.marbleHitHeight)
                for piece in friendly {
                    let center = grid.center(piece)
                    XCTAssertGreaterThan(hypot(ray.x - center.x, ray.y - center.y), grid.step / 2)
                }
            }
        }
    }

    @MainActor
    func testSelectedPawnHeadAndLegalSquareRemainDistinct() throws {
        let game = ChessGame()
        let pawn = ChessPoint(row: 6, column: 4)
        let landing = ChessPoint(row: 5, column: 4)
        let destinations = Set(game.legalMoves(from: pawn).map(\.to))
        XCTAssertTrue(destinations.contains(landing))
        let clearance = ChessBodyTargets.clearance(at: pawn, in: game, destinations: destinations)
        let targets = ChessBodyTargets(piece: try XCTUnwrap(game.piece(at: pawn)), step: 1,
                                       selected: true, clearance: clearance)
        let rig = FreeBoardRig(geometry: .init(title: .chess, aspect: 1))
        let step = CGFloat(rig.geometry.width) / 8.64
        let model = YashiPositions.chess(game, grid: BoardGrid(rows: 8, columns: 8, style: .squares,
                                                               size: rig.geometry.field), selected: pawn, tabletop: true)
        let selected = try XCTUnwrap(model.first(where: \.raised))
        // Center of the authored pawn sphere, from casework.py. The play
        // attachment sits just above the wood, whereas the model starts at zero.
        let base = CGFloat(selected.position(in: .zero).z) / selected.size.height
        let head = base + targets.height * 203.5 / 249.5 - CGFloat(rig.geometry.playHeight) / step
        for controls: SIMD3<Float>? in [nil, SIMD3<Float>(0, -0.6, -1)] {
            rig.place(head: matrix_identity_float4x4, controls: controls)
            let height = CGFloat(-rig.root.position.y - rig.geometry.playHeight) / step
            let reach = CGFloat(-rig.root.position.z) / step
            for direction: CGFloat in [-1, 1] {
                let distance = hypot(0.5, reach + direction * 2.5)
                let interceptsHead = (0..<targets.count).contains { i in
                    abs(head - targets.depth(i)) * distance / (height - head) < ChessBodyTargets.pawnRadius
                }
                XCTAssertTrue(interceptsHead)
                let landingDistance = hypot(0.5, reach + direction * 1.5)
                for i in 0..<targets.count {
                    XCTAssertLessThan(targets.depth(i) * landingDistance / height + ChessBodyTargets.pawnRadius, 1)
                }
            }
        }
    }

    @MainActor
    func testFreeChessBodiesTrackSculptureHeightsAndSelection() async throws {
        let rig = FreeBoardRig(geometry: .init(title: .chess, aspect: 1))
        rig.place(head: matrix_identity_float4x4)
        XCTAssertGreaterThan(-rig.root.position.y, 0.37)
        XCTAssertEqual(rig.root.orientation.act([0,0,1]).y, 1, accuracy: 0.001)
        let grid = BoardGrid(rows: 8, columns: 8, style: .squares, size: size)
        let kit = await YashiAtelier.shared.value
        let pieces = YashiPositions.chess(ChessGame(), grid: grid, tabletop: true)
        for item in pieces {
            guard case .chess(let piece) = item.kind else { return XCTFail() }
            let model = try XCTUnwrap(kit?.piece(item.kind))
            let height = CGFloat(model.visualBounds(relativeTo: model).max.z * item.depthScale)
            let profile = ChessBodyTargets(piece: piece, step: 1, selected: false)
            XCTAssertEqual(profile.height, height, accuracy: 0.001)
            let lifted = ChessBodyTargets(piece: piece, step: 1, selected: true)
            XCTAssertEqual(lifted.depth(1) - profile.depth(1), YashiPiece.chessLift(piece.kind), accuracy: 0.001)
            XCTAssertGreaterThan(profile.depth(0), 0)
            XCTAssertLessThan(profile.depth(profile.count-1), height + 0.01)
            XCTAssertLessThan(height / CGFloat(profile.count), 0.24)
        }
    }

    @MainActor
    func testLevelChessTapsClearRaisedPiecesAfterTurningBoard() {
        let rig = FreeBoardRig(geometry: .init(title: .chess, aspect: 1))
        rig.place(head: matrix_identity_float4x4)
        let step = CGFloat(rig.geometry.width) / 8.64
        let reach = abs(CGFloat(rig.root.position.z)) + 3.5 * sqrt(CGFloat(2)) * step
        let drop = abs(CGFloat(rig.root.position.y)) - CGFloat(rig.geometry.playHeight)
        XCTAssertLessThan(reach / drop, 1.8)
        let game = ChessGame()
        for row in [6, 7] {
            let limit = ChessBodyTargets.clearance(at: .init(row: row, column: 4), in: game, destinations: [])
            XCTAssertLessThan(limit, 0.43, "Both the king and its pawn must leave the other selectable")
        }
        let source = ChessPoint(row: 3, column: 4)
        for (dr, dc) in [(-1, 0), (0, 1), (1, 1), (0, -2), (-2, 1), (-3, 0)] {
            let to = ChessPoint(row: source.row + dr, column: source.column + dc)
            let limit = ChessBodyTargets.clearance(at: source, in: game, destinations: [to])
            for kind in [ChessKind.king, .pawn] {
                let hit = ChessBodyTargets(piece: .init(side: .white, kind: kind), step: 1,
                                            selected: true, clearance: limit)
                XCTAssertGreaterThan(hit.depth(0), YashiPiece.lift)
                let extent = hit.depth(hit.count - 1) * reach / drop + 0.35
                XCTAssertLessThan(extent, sqrt(CGFloat(dr * dr + dc * dc)))
            }
        }
    }

    @MainActor
    func testBoardOpensBelowTheControlsEvenWhenLookingToTheSide() async {
        let eye: SIMD3<Float> = [1,1.5,0.8]
        let head = Transform(rotation: simd_quatf(angle: -0.81, axis: [0,1,0]), translation: eye)
        for title in BoardTitle.allCases {
            let rig = FreeBoardRig(geometry: .init(title: title, aspect: title.newRound().view(for: 0).boardAspect))
            var samples = 0
            await rig.placeWhenReady(controls: {
                samples += 1
                return samples == 1 ? nil : eye + SIMD3(0, -0.1, -1.5)
            }) {
                XCTAssertEqual(samples, 2, "Wait for the window before sampling the wearer")
                return head.matrix
            }
            XCTAssertEqual(samples, 3, "Refresh the controls immediately after tracking")
            XCTAssertEqual(rig.root.position.x, eye.x, accuracy: 0.001)
            XCTAssertLessThan(rig.root.position.y, eye.y - 0.1)
            XCTAssertEqual(rig.root.position.z, eye.z - (title == .chess ? 0.55 : 0.63), accuracy: 0.001)
            // Reset to the moved controls without adopting window pitch.
            rig.place(head: head.matrix, controls: eye + SIMD3(-1, -0.25, -1))
            let delta = rig.root.position - eye
            XCTAssertEqual(delta.x, delta.z, accuracy: 0.001)
            XCTAssertLessThan(delta.x, 0)
            XCTAssertEqual(rig.root.orientation.act([0,0,1]).y, 1, accuracy: 0.001)
        }
    }

    @MainActor
    func testReturningBoardKeepsAdjustmentRelativeToTheNewSeatAndWindow() throws {
        let turn = simd_quatf(angle: .pi / 2, axis: [0, 1, 0])
        let movedEye = SIMD3<Float>(1, 1.5, -2)
        for title in BoardTitle.allCases {
            let geometry = FreeBoardGeometry(title: title, aspect: title.newRound().view(for: 0).boardAspect)
            let original = FreeBoardRig(geometry: geometry)
            original.place(head: matrix_identity_float4x4)
            // A full zoom at the normal seat still clears the nearest piece.
            original.root.scale = .init(repeating: 2)
            let zoomed = try XCTUnwrap(original.savedPose)
            let next = FreeBoardRig(geometry: geometry)
            next.place(head: matrix_identity_float4x4, returning: zoomed)
            XCTAssertEqual(next.root.scale.x, 2, accuracy: 0.001, title.rawValue)
            original.root.position += [0.14, 0.16, -0.08]
            original.root.orientation = simd_quatf(angle: -0.23, axis: [1, 0, 0])
            original.root.scale = .init(repeating: 1.24)
            let pose = try XCTUnwrap(original.savedPose)
            next.place(head: matrix_identity_float4x4, returning: pose)
            XCTAssertLessThan(distance(next.root.position, original.root.position), 0.001)
            next.place(head: Transform(translation: movedEye).matrix,
                       controls: movedEye + [-1, 0, 0], returning: pose)
            XCTAssertLessThan(distance(next.root.position, movedEye + turn.act(original.root.position)), 0.001)
            XCTAssertEqual(abs(dot(next.root.orientation.vector, (turn * original.root.orientation).vector)),
                           1, accuracy: 0.001)
            XCTAssertLessThan(distance(next.root.scale, original.root.scale), 0.001)
        }
    }

    @MainActor
    func testUnusableOrUnrelatedPoseFallsBackToStartingPosition() {
        let board = FreeBoardGeometry(title: .go, aspect: 1)
        let rig = FreeBoardRig(geometry: board)
        rig.place(head: matrix_identity_float4x4)
        let start = rig.root.transform
        for center: SIMD3<Float> in [[0, 0, 0.7], [0, -0.1, -0.39], [0, 0, -3], [.nan, 0, -0.7]] {
            let pose = FreeBoardPose(geometry: board, origin: start,
                                     current: Transform(rotation: start.rotation, translation: center))
            XCTAssertNil(pose.restored(for: board, origin: start, eye: .zero))
            rig.place(head: matrix_identity_float4x4, returning: pose)
            XCTAssertEqual(rig.root.position, start.translation)
        }
        rig.root.scale = .init(repeating: 3)
        XCTAssertNil(rig.savedPose?.restored(for: board, origin: start, eye: .zero))
        rig.root.scale = .one
        XCTAssertNil(rig.savedPose?.restored(for: .init(title: .chess, aspect: 1), origin: start, eye: .zero))
        rig.placement.begin(rig.root)
        XCTAssertNil(rig.savedPose)
    }

    @MainActor
    func testRestoreClearanceIncludesTheRaisedKingAndFeet() {
        let board = FreeBoardGeometry(title: .chess, aspect: 1)
        let rig = FreeBoardRig(geometry: board)
        rig.place(head: matrix_identity_float4x4)
        let initial = rig.root.transform
        rig.root.scale = .init(repeating: 2)
        // The wood alone clears 22 cm. The near king would be closer.
        rig.root.position = [0, -0.32, -0.38]
        XCTAssertNil(rig.savedPose?.restored(for: board, origin: initial, eye: .zero))
        rig.root.position.y = -0.4
        XCTAssertNotNil(rig.savedPose?.restored(for: board, origin: initial, eye: .zero))
        // Turn the board over with a felt foot directly below the eye.
        rig.root.orientation = simd_quatf(angle: .pi / 2, axis: [1, 0, 0])
        rig.root.position = [0.43, -0.32, -0.43]
        XCTAssertNil(rig.savedPose?.restored(for: board, origin: initial, eye: .zero))
    }

    @MainActor
    func testOnlyCurrentMatchRetainsPlacementAndResetClearsIt() async throws {
        let space = FreeBoardSpace()
        let frame = FreeBoardFrame(inputs: .init(position: BoardTitle.go.newRound().view(for: 0)),
                                   surface: AnyView(EmptyView()))
        let rig = FreeBoardRig(geometry: .init(title: .go, aspect: 1))
        var pose: FreeBoardPose?
        let binding = Binding(get: { pose }, set: { pose = $0 })
        let first = UUID(), second = UUID()
        await space.present(first, board: frame, locale: .current, covered: false, pose: binding) { true } dismiss: {}
        rig.place(head: matrix_identity_float4x4)
        space.didPosition(first, request: space.reset, rig: rig)
        rig.root.scale = .init(repeating: 1.2)
        rig.placement.align(rig.root, to: .vertical, animated: false)
        space.didClose(first, interrupted: false)
        XCTAssertNil(space.returningPose)
        await space.present(second, board: frame, locale: .current, covered: false, pose: binding) { true } dismiss: {}
        space.didClose(first)
        let next = FreeBoardRig(geometry: rig.geometry)
        next.place(head: matrix_identity_float4x4, returning: try XCTUnwrap(space.returningPose))
        XCTAssertEqual(next.root.orientation.act([0,0,1]).y, 0, accuracy: 0.001)
        XCTAssertEqual(next.root.scale.x, 1.2, accuracy: 0.001)
        space.didPosition(second, request: space.reset, rig: next)
        space.resetPosition()
        XCTAssertNil(space.returningPose)
        await next.placeWhenReady { nil }
        XCTAssertTrue(next.root.isEnabled, "A failed reset must leave the visible board usable")
        space.didPosition(second, request: space.reset, rig: next)
        space.didClose(second)
        XCTAssertNil(pose, "A failed reset must not bring back the old adjustment on reopening")
        next.root.position.x += 0.1
        XCTAssertNotNil(next.savedPose, "A new adjustment after a failed reset should still be kept")
    }

    @MainActor
    func testFreeBoardLevelPlacementAndRimOnlyManipulation() throws {
        let rig = FreeBoardRig(geometry: .init(title: .xiangqi, aspect: 9.6/10.6))
        let yaw = simd_quatf(angle: .pi / 2, axis: [0, 1, 0])
        let pitch = simd_quatf(angle: -0.47, axis: [1, 0, 0])
        let pose = Transform(rotation: yaw * pitch, translation: [2, 1.5, 1])
        XCTAssertFalse(FreeBoardRig.usable(matrix_identity_float4x4))
        XCTAssertTrue(FreeBoardRig.usable(pose.matrix))
        rig.place(head: pose.matrix)
        XCTAssertEqual(rig.root.position.x, 1.37, accuracy: 0.001)
        XCTAssertEqual(rig.root.position.y, 1.16, accuracy: 0.001)
        XCTAssertEqual(rig.root.position.z, 1, accuracy: 0.001)
        XCTAssertEqual(rig.root.orientation.act([0, 0, 1]).y, 1, accuracy: 0.001)
        XCTAssertFalse(rig.root.components.has(CollisionComponent.self))
        XCTAssertFalse(rig.heldEdge.isEnabled)
        rig.lock(false, holding: true)
        XCTAssertTrue(rig.heldEdge.isEnabled)
        rig.lock(false)
        XCTAssertFalse(rig.heldEdge.isEnabled)
        XCTAssertLessThan(rig.underside.visualBounds(relativeTo: rig.root).max.z, -0.035)
        XCTAssertEqual(rig.underside.children.filter { !$0.children.isEmpty }.count, 4)
        func checkDecoration(_ entity: Entity) {
            XCTAssertFalse(entity.components.has(InputTargetComponent.self))
            XCTAssertFalse(entity.components.has(CollisionComponent.self))
            for child in entity.children { checkDecoration(child) }
        }
        checkDecoration(rig.heldEdge)
        checkDecoration(rig.underside)
        XCTAssertEqual(rig.grips.children.count, 4)
        for rail in rig.grips.children {
            let bounds = rail.visualBounds(relativeTo: rig.root)
            XCTAssertTrue(abs(bounds.center.x) - bounds.extents.x / 2 >= rig.geometry.width / 2 - 0.001 ||
                          abs(bounds.center.y) - bounds.extents.y / 2 >= rig.geometry.height / 2 - 0.001)
            XCTAssertTrue(rail.components[ManipulationComponent.HitTarget.self]?.redirectedEntity === rig.root)
        }
        let behavior = try XCTUnwrap(rig.root.components[ManipulationComponent.self])
        XCTAssertEqual(behavior.releaseBehavior, .stay)
        XCTAssertEqual(behavior.dynamics.scalingBehavior, .unconstrained)
        XCTAssertEqual(behavior.dynamics.secondaryRotationBehavior, .unconstrained)
        rig.root.scale = SIMD3(repeating: 1.7)
        rig.lock(true, holding: true)
        XCTAssertFalse(rig.heldEdge.isEnabled)
        XCTAssertFalse(rig.root.components.has(ManipulationComponent.self))
        XCTAssertTrue(rig.grips.children.allSatisfy { $0.components[InputTargetComponent.self]?.isEnabled == false })
        rig.place(head: matrix_identity_float4x4)
        XCTAssertEqual(rig.root.scale, SIMD3(repeating: 1))
        XCTAssertFalse(rig.root.components.has(ManipulationComponent.self))
        rig.lock(false)
        XCTAssertTrue(rig.root.components.has(ManipulationComponent.self))
    }

    @MainActor
    func testCollapsedInformationReappearsForARequiredDecision() async {
        let space = FreeBoardSpace()
        let id = UUID()
        let position = BoardTitle.go.newRound().view(for: 0)
        let view = FreeBoardFrame(inputs: .init(position: position), surface: AnyView(EmptyView()))
        await space.present(id, board: view, locale: .current, covered: false) { true } dismiss: { XCTFail() }
        space.didPosition(id, request: space.reset)
        space.detailsVisible = false
        space.update(id, board: view, locale: .current, covered: false)
        XCTAssertFalse(space.detailsVisible)
        let pending = FreeBoardFrame(inputs: .init(position: position, pending: UUID()),
                                     surface: AnyView(EmptyView()))
        space.update(UUID(), board: pending, locale: .current, covered: false)
        XCTAssertFalse(space.detailsVisible)
        space.update(id, board: pending, locale: .current, covered: false)
        XCTAssertTrue(space.detailsVisible)
        space.update(id, board: view, locale: .current, covered: false)
        XCTAssertFalse(space.detailsVisible)

        let stale = await space.prepareReturn(UUID(), animated: false)
        XCTAssertFalse(stale)
        XCTAssertTrue(space.canAlign)
        let switched = await space.prepareReturn(id, animated: false)
        XCTAssertTrue(switched)
        XCTAssertFalse(space.canAlign)
        let repeated = await space.prepareReturn(id, animated: false)
        XCTAssertFalse(repeated)
        space.didClose(id)
        XCTAssertFalse(space.returning)
        XCTAssertNil(space.windowRequest)
    }

    @MainActor
    func testOrdinarySelectionsAndModeSwitchRespectCollapsedDetails() async throws {
        let space = FreeBoardSpace()
        var expanded = true
        let choice = Binding(get: { expanded }, set: { expanded = $0 })
        let id = UUID()
        let star = BoardTitle.star.newRound().view(for: 0)
        guard case .star(let match) = star else { return XCTFail() }
        var inputs = FreeBoardInputs(position: star)
        func frame(_ inputs: FreeBoardInputs) -> FreeBoardFrame {
            .init(inputs: inputs, surface: AnyView(EmptyView()))
        }
        await space.present(id, board: frame(inputs), locale: .current, covered: false,
                            detailsChoice: choice) { true } dismiss: {}
        space.detailsVisible = false
        let origin = try XCTUnwrap(StarPoint.all.first { match.board.piece(at: $0) == match.board.turn })
        inputs.route.tap(origin, in: match.board)
        XCTAssertTrue(inputs.hasSelection)
        space.update(id, board: frame(inputs), locale: .current, covered: false)
        XCTAssertFalse(space.detailsVisible)
        let army = FreeBoardInputs(position: BoardTitle.junqi.newRound().view(for: 0),
                                   pick: JunqiPick(origin: 30))
        XCTAssertTrue(army.hasSelection)
        XCTAssertFalse(army.needsDetails)
        inputs.recovery = .discovery
        space.update(id, board: frame(inputs), locale: .current, covered: false)
        XCTAssertTrue(space.detailsVisible)
        // Leaving during a forced prompt must save the user's original preference.
        space.didClose(id, interrupted: false)
        XCTAssertFalse(expanded)
        inputs.recovery = .none
        await space.present(UUID(), board: frame(inputs), locale: .current, covered: false,
                            detailsChoice: choice) { true } dismiss: {}
        XCTAssertFalse(space.detailsVisible)
    }

    @MainActor
    func testNoMotionOrMissingTrackingCannotShowTwoUnalignedBoards() async {
        for animated in [true, false] {
            let space = FreeBoardSpace(), owner = UUID()
            let board = FreeBoardFrame(inputs: .init(position: BoardTitle.go.newRound().view(for: 0)),
                                       surface: AnyView(EmptyView()))
            await space.present(owner, board: board, locale: .current, covered: false) { true } dismiss: {}
            space.didPosition(owner, request: space.reset)
            XCTAssertFalse(space.suppressTabletop)
            let didReturn = await space.prepareReturn(owner, animated: animated)
            XCTAssertTrue(didReturn)
            XCTAssertTrue(space.windowVisible && space.suppressTabletop)
            space.didClose(owner)
            XCTAssertFalse(space.suppressTabletop)
        }
    }

    @MainActor
    func testHandoffChecksLiveWindowBeforeDissolving() async {
        let source = Transform(scale: .init(repeating: 0.6), translation: [0, 1.5, -1])
        var live = source
        live.translation.x += 0.001
        XCTAssertTrue(FreeBoardSpace.registered(source, with: live))
        live.translation.x += 0.18
        XCTAssertFalse(FreeBoardSpace.registered(source, with: live))
        live = source
        live.scale *= 1.05
        XCTAssertFalse(FreeBoardSpace.registered(source, with: live))
        live = source
        live.rotation = simd_quatf(angle: 0.1, axis: [0, 0, 1])
        XCTAssertFalse(FreeBoardSpace.registered(source, with: live))
        XCTAssertFalse(FreeBoardSpace.registered(source, with: nil))
        let detached = FreeBoardSpace()
        let rig = FreeBoardRig(geometry: .init(title: .go, aspect: 1))
        let stable = await detached.staysRegistered(source, rig: rig, for: FreeBoardSpace.fade)
        XCTAssertFalse(stable)
    }

    @MainActor
    func testWindowWaitsForItsOwnBoardAndRestoresAfterInterruptedOpen() async {
        let space = FreeBoardSpace(), owner = UUID()
        let frame = FreeBoardFrame(inputs: .init(position: BoardTitle.go.newRound().view(for: 0)),
                                   surface: AnyView(EmptyView()))
        await space.present(owner, board: frame, locale: .current, covered: false, fromWindow: true) {
            XCTAssertTrue(space.windowVisible)
            return true
        } dismiss: { XCTFail() }
        XCTAssertFalse(space.detailsVisible)
        space.lifted(UUID(), request: space.reset)
        space.lifted(owner, request: space.reset + 1)
        XCTAssertTrue(space.windowVisible)
        space.lifted(owner, request: space.reset)
        XCTAssertFalse(space.windowVisible)
        XCTAssertTrue(space.keepsWindowMounted(owner))
        XCTAssertFalse(space.keepsWindowMounted(UUID()))
        space.didPosition(owner, request: space.reset)
        XCTAssertFalse(space.keepsWindowMounted(owner))
        space.resetPosition()
        XCTAssertFalse(space.keepsWindowMounted(owner))
        space.didClose(owner)
        await space.present(UUID(), board: frame, locale: .current, covered: false, fromWindow: true) {
            XCTAssertTrue(space.windowVisible)
            return false
        } dismiss: { XCTFail() }
        XCTAssertNil(space.owner)
        XCTAssertFalse(space.windowVisible)
    }

    @MainActor
    func testRoomKeepsWindowRequestWhenRematchRetiresAnimatingTable() async {
        var display = BoardPresentation.free
        let room = Binding(get: { display }, set: { display = $0 })
        let space = FreeBoardSpace(), owner = UUID()
        let frame = FreeBoardFrame(inputs: .init(position: BoardTitle.go.newRound().view(for: 0)),
                                   surface: AnyView(EmptyView()))
        await space.present(owner, board: frame, locale: .current, covered: false,
                            presentation: room) { true } dismiss: {}
        space.requestWindow(UUID())
        XCTAssertEqual(display, .free)
        space.requestWindow(owner)
        XCTAssertEqual(space.windowRequest, owner)
        XCTAssertEqual(display, .window)
        // Simulate removal before the return task has even had time to run.
        space.leave(owner) {}
        let lateReturn = await space.prepareReturn(owner, animated: true)
        XCTAssertFalse(lateReturn)
        XCTAssertNil(space.windowRequest)
        XCTAssertEqual(display, .window)
    }

    @MainActor
    func testAlignmentWaitsForPlacementAndRejectsStaleReadiness() async {
        let space = FreeBoardSpace()
        let id = UUID()
        let view = FreeBoardFrame(inputs: .init(position: BoardTitle.chess.newRound().view(for: 0)),
                                  surface: AnyView(EmptyView()))
        await space.present(id, board: view, locale: .current, covered: false) { true } dismiss: { XCTFail() }
        XCTAssertFalse(space.canAlign)
        space.didPosition(UUID(), request: space.reset)
        XCTAssertFalse(space.canAlign)
        space.didPosition(id, request: space.reset)
        XCTAssertTrue(space.canAlign)
        let first = space.reset
        space.resetPosition()
        space.didPosition(id, request: first)
        XCTAssertFalse(space.canAlign)
        space.didPosition(id, request: space.reset)
        XCTAssertTrue(space.canAlign)
        space.locked = true
        XCTAssertFalse(space.canAlign)
        space.didClose(id)
        let retry = UUID()
        await space.present(retry, board: view, locale: .current, covered: false) { true } dismiss: { XCTFail() }
        space.didPosition(id, request: space.reset)
        space.didClose(id)
        XCTAssertEqual(space.owner, retry)
        XCTAssertFalse(space.canAlign)
        space.didPosition(retry, request: space.reset)
        XCTAssertTrue(space.canAlign)
    }

    @MainActor
    func testOnlyInterruptedSpacesSuspendTheRoomPresentation() async {
        let space = FreeBoardSpace()
        let frame = FreeBoardFrame(inputs: .init(position: BoardTitle.go.newRound().view(for: 0)),
                                   surface: AnyView(EmptyView()))
        var mode = BoardPresentation.free
        let choice = Binding(get: { mode }, set: { mode = $0 })
        let first = UUID()
        await space.present(first, board: frame, locale: .current, covered: false, presentation: choice) {
            space.leave(first) { XCTFail("The space is still opening") }
            return true
        } dismiss: {}
        XCTAssertEqual(mode, .free)

        let cancelled = UUID()
        await space.present(cancelled, board: frame, locale: .current, covered: false, presentation: choice) {
            space.leave(cancelled) { XCTFail("The space is still opening") }
            return false
        } dismiss: { XCTFail() }
        XCTAssertEqual(mode, .suspended)

        mode = .free
        let second = UUID()
        await space.present(second, board: frame, locale: .current, covered: false, presentation: choice) {
            true
        } dismiss: { XCTFail() }
        space.didClose(first)
        XCTAssertEqual(mode, .free)
        space.didClose(second)
        XCTAssertEqual(mode, .suspended)

        mode = .free
        await space.present(UUID(), board: frame, locale: .current, covered: false, presentation: choice) {
            false
        } dismiss: { XCTFail() }
        XCTAssertEqual(mode, .suspended)
    }

    @MainActor
    func testExitingDuringPresentationAndSystemDismissalReleaseTheBoard() async {
        let space = FreeBoardSpace()
        let id = UUID()
        let view = FreeBoardFrame(inputs: .init(position: BoardTitle.xiangqi.newRound().view(for: 0)),
                                  surface: AnyView(EmptyView()))
        var dismissals = 0
        await space.present(id, board: view, locale: .current, covered: false) {
            space.leave(id) { XCTFail("Still presenting") }
            return true
        } dismiss: { dismissals += 1 }
        XCTAssertEqual(dismissals, 1)
        XCTAssertNil(space.board)
        await space.present(id, board: view, locale: .current, covered: false) { false } dismiss: { XCTFail() }
        XCTAssertNil(space.owner)
        XCTAssertFalse(space.busy)
        await space.present(id, board: view, locale: .current, covered: false) { true } dismiss: { XCTFail() }
        XCTAssertTrue(space.opened)
        space.locked = true
        space.update(UUID(), board: view, locale: .current, covered: true)
        XCTAssertFalse(space.covered)
        space.update(id, board: view, locale: .current, covered: true)
        XCTAssertTrue(space.covered)
        XCTAssertTrue(space.locked)
        space.didClose(UUID())
        XCTAssertEqual(space.owner, id)
        XCTAssertTrue(space.opened)
        space.didClose(id)
        XCTAssertNil(space.owner)
        XCTAssertNil(space.board)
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
    func testBlenderLibraryCoversEveryBoardAndPiece() async throws {
        let loaded = await YashiAtelier.shared.value
        let kit = try XCTUnwrap(loaded)
        XCTAssertNotNil(kit.light)
        for outline: YashiOutline? in [nil, .star, .cross] {
            let board = try XCTUnwrap(kit.board(outline))
            let body = board.visualBounds(relativeTo: board)
            XCTAssertLessThan(body.max.z, 0)
            XCTAssertEqual(body.min.z, outline == nil ? -1.192 : -1.10, accuracy: 0.0001)
        }
        let grid = BoardGrid(rows: 8, columns: 8, style: .squares, size: size)
        var kinds = Set(YashiPositions.chess(ChessGame(), grid: grid).map(\.kind))
        kinds.formUnion([.disk, .chessMedallion, .tile(nil), .stone(black: true), .stone(black: false)])
        for seat in 0..<6 { kinds.formUnion([.tile(seat), .marble(seat)]) }
        var names = Set<String>()
        for kind in kinds {
            let piece = try XCTUnwrap(kit.piece(kind), "\(kind)")
            names.insert(piece.name)
            let bounds = piece.visualBounds(relativeTo: piece)
            XCTAssertTrue((0.55...0.96).contains(bounds.extents.x), piece.name)
            XCTAssertGreaterThan(bounds.extents.z, 0.17, piece.name)
            XCTAssertTrue(piece.model?.materials.allSatisfy {
                ($0 as? PhysicallyBasedMaterial)?.baseColor.texture != nil
            } == true)
        }
        XCTAssertEqual(names.count, 29)
        for black in [true, false] {
            let stone = YashiPiece(.stone(black: black), .zero, 1)
            let mesh = try XCTUnwrap(kit.piece(stone.kind))
            let top = mesh.visualBounds(relativeTo: mesh).max.z + stone.position(in: .zero).z
            XCTAssertLessThan(top, Float(YashiPiece.gomokuMarkHeight))
        }
    }

    @MainActor
    func testFreeBoardUndersideClearsThePlayingSurface() async {
        for title in BoardTitle.allCases {
            let geometry = FreeBoardGeometry(title: title, aspect: title.newRound().view(for: 0).boardAspect)
            let layer = await YashiModelLayer.atelierLayer(goban: title == .go)
            layer.display([], in: geometry.field, margin: geometry.margin,
                          outline: title == .star ? .star : nil)
            let bottom = layer.visualBounds(relativeTo: layer).min.z * geometry.unit
            XCTAssertLessThanOrEqual(bottom, -geometry.depth + 0.0001, title.rawValue)
            XCTAssertGreaterThan(bottom, -geometry.back, title.rawValue)
        }
    }

    @MainActor
    func testPlayingSetUsesTurnedBowlsAndGoStones() async throws {
        let kit = await YashiAtelier.go.value
        let set = try XCTUnwrap(kit)
        let board = try XCTUnwrap(set.board(nil))
        let bounds = board.visualBounds(relativeTo: board)
        XCTAssertEqual(bounds.max.z, 0, accuracy: 0.0001)
        XCTAssertEqual(bounds.min.z, -0.096, accuracy: 0.0001)
        XCTAssertEqual(bounds.extents.x, 1, accuracy: 0.0001)
        for black in [true, false] {
            let bowl = try XCTUnwrap(set.bowl(black: black))
            let stone = try XCTUnwrap(set.piece(.stone(black: black)))
            XCTAssertEqual(bowl.visualBounds(relativeTo: bowl).min.z, 0, accuracy: 0.0001)
            XCTAssertEqual(bowl.visualBounds(relativeTo: bowl).extents.x, 1, accuracy: 0.001)
            XCTAssertEqual(stone.visualBounds(relativeTo: stone).extents.x, 0.93, accuracy: 0.001)
            XCTAssertEqual(stone.visualBounds(relativeTo: stone).min.z, 0, accuracy: 0.001)
            for model in [bowl, stone, board] {
                XCTAssertTrue(model.model?.materials.allSatisfy {
                    ($0 as? PhysicallyBasedMaterial)?.baseColor.texture != nil
                } == true)
            }
        }
    }

    private let size = CGSize(width: 600, height: 600)

    @MainActor
    func testProjectionMatchesHitTargetsAndRemovesRewoundPieces() async throws {
        let layer = await YashiModelLayer.atelierLayer()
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
        XCTAssertTrue(overhead.allSatisfy { $0.kind == .chessMedallion })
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

    @MainActor
    func testWindowFlipBackPrintTracksOnlyStationaryConcealedTiles() throws {
        XCTAssertNotNil(YashiBackInk.material)
        let geometry = FreeBoardGeometry(title: .junqi, aspect: 0.76)
        var game = JunqiGame(variant: .flip, startingSeat: 0)
        let view = game.view(for: 0)
        let display = JunqiDisplay(view: view, canAct: true)
        let points = view.board.points.filter { display.canReveal($0) }
        XCTAssertEqual(points.count, 50)
        let held = try XCTUnwrap(points.first)
        let queued = try XCTUnwrap(points.last)
        for rotation in [0, 2] {
            let grid = JunqiGrid(board: view.board, size: geometry.size, rotation: rotation)
            let free = YashiPositions.junqi(display, grid: grid)
            XCTAssertNil(YashiBackInk.batch(free, in: geometry.size))
            let resting = YashiPositions.junqi(display, grid: grid, stampBacks: true)
            let marks = YashiBackInk.transforms(resting, in: geometry.size)
            XCTAssertEqual(marks.count, 50)
            XCTAssertNotNil(YashiBackInk.batch(resting, in: geometry.size))
            for (point, mark) in zip(points, marks) {
                let center = grid.center(point)
                XCTAssertEqual(mark.translation.x, Float(center.x - geometry.size.width / 2), accuracy: 0.001)
                XCTAssertEqual(mark.translation.y, Float(geometry.size.height / 2 - center.y), accuracy: 0.001)
                XCTAssertEqual(mark.translation.z, Float(grid.height * 0.21), accuracy: 0.001)
            }
            let moving = YashiPositions.junqi(display, grid: grid, stampBacks: true, held: held, queued: queued)
            XCTAssertEqual(moving.filter { !$0.printedBack }.map(\.center), [grid.center(held), grid.center(queued)])
        }
        XCTAssertTrue(game.play(.flip(held), by: 0))
        let grid = JunqiGrid(board: view.board, size: geometry.size, rotation: 0)
        let turned = JunqiDisplay(view: game.view(for: nil))
        let pieces = YashiPositions.junqi(turned, grid: grid, stampBacks: true)
        XCTAssertEqual(YashiBackInk.transforms(pieces, in: geometry.size).count, 49)
        XCTAssertFalse(try XCTUnwrap(pieces.first { $0.center == grid.center(held) }).printedBack)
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
                XCTAssertEqual(publicTiles, YashiPositions.junqi(JunqiDisplay(view: spectator), grid: grid,
                                                                  stampBacks: true))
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
    func testBatchedStonesRoundTripAndReuse() async throws {
        let layer = await YashiModelLayer.atelierLayer(goban: true)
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
    }

    @MainActor
    func testDenseBoardUpdateCost() async {
        let layer = await YashiModelLayer.atelierLayer(goban: true)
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
