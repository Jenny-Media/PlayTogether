import ARKit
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
    @MainActor
    func testReleaseRequiresValidPreviewForAllSixGames() {
        let level = simd_quatf(angle: -.pi / 2, axis: [1,0,0])
        let table = BoardSurface(kind: .table, extent: .init(translation: [0,0.8,0]), width: 1, height: 1)
        let floor = BoardSurface(kind: .floor, extent: .identity, width: 2, height: 2)
        let wall = BoardSurface(kind: .wall, extent: .init(rotation: level.inverse), width: 2, height: 2)
        for title in BoardTitle.allCases {
            let geometry = FreeBoardGeometry(title: title, aspect: title.newRound().view(for: 0).boardAspect)
            let foot = geometry.footprint
            let board = Entity()
            let snap = BoardPlacement(footprint: foot, surfaces: [UUID(): table, UUID(): floor, UUID(): wall])
            for surface in [table, floor, wall] {
                let normal = surface.extent.rotation.act([0,1,0])
                let contact = surface.extent.translation + normal * foot.footDepth
                let held = contact + normal * 0.03
                board.transform = Transform(rotation: surface.kind == .wall ? Transform.identity.rotation : level, translation: held)
                snap.begin(board)
                XCTAssertTrue(snap.preview.isEnabled, "\(title.rawValue) \(surface.kind)")
                XCTAssertLessThan(simd_distance(snap.preview.position, contact), 0.0001)
                XCTAssertTrue(snap.preview.children.allSatisfy { !$0.components.has(InputTargetComponent.self) })
                XCTAssertEqual(board.position, held)
                snap.release(cancelled: true)
                snap.end(board)
                XCTAssertEqual(board.position, held)
                snap.begin(board)
                snap.release(cancelled: false)
                snap.end(board)
                XCTAssertLessThan(simd_distance(board.position, contact), 0.0001)
                XCTAssertFalse(snap.preview.isEnabled)
                snap.begin(board)
                board.position += normal * 0.25
                snap.update(board)
                XCTAssertFalse(snap.preview.isEnabled)
                snap.release(cancelled: false)
                snap.end(board)
                XCTAssertGreaterThan(simd_distance(board.position, contact), 0.08)
            }
            board.transform = Transform(rotation: level, translation: [0,0.08,0])
            snap.begin(board)
            snap.stop()
            snap.release(cancelled: false)
            snap.end(board)
            XCTAssertFalse(snap.preview.isEnabled)
            XCTAssertEqual(board.position.y, 0.08, accuracy: 0.001)
        }
    }

    func testPlaneDetectionAcceptsPendingLabelsButRejectsKnownObstacles() {
        XCTAssertEqual(BoardSurface.kind(alignment: .horizontal, classification: .none), .level)
        XCTAssertEqual(BoardSurface.kind(alignment: .vertical, classification: .none), .wall)
        XCTAssertEqual(BoardSurface.kind(alignment: .horizontal, classification: .floor), .floor)
        XCTAssertEqual(BoardSurface.kind(alignment: .horizontal, classification: .table), .table)
        XCTAssertEqual(BoardSurface.kind(alignment: .vertical, classification: .wall), .wall)
        for object in [SurfaceClassification.window, .door, .ceiling, .tv, .seat, .stairs] {
            XCTAssertNil(BoardSurface.kind(alignment: .horizontal, classification: object))
            XCTAssertNil(BoardSurface.kind(alignment: .vertical, classification: object))
        }
    }

    @MainActor
    func testGripFeedbackAndPlaneClassificationThroughRelease() {
        let board = Entity()
        let space = FreeBoardSpace()
        let id = UUID()
        let snap = BoardPlacement(footprint: .init(width: 0.5, height: 0.5, footDepth: 0.05))
        board.position.y = 0.20
        snap.begin(board, reportingTo: space)
        XCTAssertEqual(space.snapHint, .search)
        snap.setSurface(.init(kind: .level, extent: .identity, width: 2, height: 2), id: id)
        XCTAssertEqual(space.snapHint, .align)
        board.orientation = simd_quatf(angle: -.pi / 2, axis: [1,0,0])
        snap.update(board)
        XCTAssertEqual(space.snapHint, .ready)
        snap.release(cancelled: false)
        snap.setSurface(.init(kind: .floor, extent: .identity, width: 2, height: 2), id: id)
        snap.end(board)
        XCTAssertNil(space.snapHint)
        XCTAssertEqual(board.position.y, 0.05, accuracy: 0.001)
        snap.begin(board, reportingTo: space)
        snap.stop()
        XCTAssertNil(space.snapHint)
        XCTAssertFalse(snap.ready.isEnabled)
    }

    @MainActor
    func testTiltedApproachShowsDistinctPreviewBeforeAligningOnRelease() {
        let foot = BoardFootprint(width: 0.51, height: 0.56, footDepth: 0.051)
        let flat = simd_quatf(angle: -.pi/2, axis: [1,0,0])
        for kind in [BoardSurface.Kind.wall, .level, .floor, .table] {
            let normal: SIMD3<Float> = kind == .wall ? [0,0,1] : [0,1,0]
            let surface = BoardSurface(kind: kind, extent: .init(rotation: kind == .wall ? flat.inverse : Transform().rotation),
                                       width: 2, height: 2)
            let snap = BoardPlacement(footprint: foot, surfaces: [UUID(): surface])
            let board = Entity()
            let aligned = kind == .wall ? Transform().rotation : flat
            board.orientation = aligned * simd_quatf(angle: .pi / 5, axis: [1,0,0])
            board.position = normal * (foot.footDepth + 0.19)
            snap.begin(board)
            XCTAssertFalse(snap.ready.isEnabled)
            board.position -= normal * 0.03
            snap.update(board)
            XCTAssertTrue(snap.ready.isEnabled)
            XCTAssertTrue(snap.preview.isEnabled)
            XCTAssertFalse(snap.ready.children.isEmpty)
            XCTAssertTrue(snap.ready.children.allSatisfy { !$0.components.has(InputTargetComponent.self) })
            XCTAssertLessThan(simd_distance(snap.preview.orientation.act([0,0,1]), normal), 0.0001)
            let expected = snap.preview.position
            snap.release(cancelled: false)
            board.position += normal * 0.04
            snap.end(board)
            XCTAssertFalse(snap.ready.isEnabled)
            XCTAssertEqual(simd_distance(board.position, expected), 0, accuracy: 0.0001)
            XCTAssertLessThan(simd_distance(board.orientation.act([0,0,1]), normal), 0.0001)
            board.position = normal * (foot.footDepth + 0.03)
            board.orientation = aligned * simd_quatf(angle: .pi / 4, axis: [1,0,0])
            snap.begin(board)
            XCTAssertFalse(snap.preview.isEnabled)
            snap.cancel()
        }
        let underside = BoardSurface(kind: .level, extent: .init(rotation: flat * flat), width: 2, height: 2)
        XCTAssertNil(underside.target(for: Transform(rotation: flat.inverse), footprint: foot))
    }

    func testTableAndFloorSnapAtFeetPreservingScaleAndHeading() throws {
        let foot = BoardFootprint(width: 0.51, height: 0.56, footDepth: 0.051)
        let forward = simd_quatf(angle: -.pi/2, axis: [1,0,0])
        let yaw = simd_quatf(angle: 0.4, axis: [0,1,0])
        for kind in [BoardSurface.Kind.floor, .table] {
            let h: Float = kind == .table ? 0.8 : 0
            let surface = BoardSurface(kind: kind, extent: Transform(translation: [0,h,0]), width: 1, height: 1)
            var held = Transform(scale: .init(repeating: 1.2), rotation: yaw * forward,
                                 translation: [0,h+0.1,0])
            let result = try XCTUnwrap(surface.target(for: held, footprint: foot))
            XCTAssertEqual(result.translation.y, h+0.051*1.2, accuracy: 0.0001)
            XCTAssertEqual(result.scale, held.scale)
            XCTAssertEqual(simd_distance(result.rotation.act([1,0,0]), held.rotation.act([1,0,0])), 0, accuracy: 0.001)
            held.rotation *= simd_quatf(angle: 0.14, axis: [1,0,0])
            let level = try XCTUnwrap(surface.target(for: held, footprint: foot))
            XCTAssertEqual(level.rotation.act([0,0,1]).y, 1, accuracy: 0.001)
            held.translation.x = 0.13 // the rotated rim would hang off
            XCTAssertNil(surface.target(for: held, footprint: foot))
            held.translation.x = 0
            held.translation.y += 0.15 // lifted beyond the 18 cm capture range
            XCTAssertNil(surface.target(for: held, footprint: foot))
            held.translation.y -= 0.15
            held.rotation *= simd_quatf(angle: 0.65, axis: [1,0,0])
            XCTAssertNil(surface.target(for: held, footprint: foot))
        }
    }

    func testWallMountFacesOutAndStandsUpright() throws {
        let foot = BoardFootprint(width: 0.51, height: 0.56, footDepth: 0.051)
        let wall = BoardSurface(kind: .wall, extent: Transform(rotation: simd_quatf(angle: .pi/2, axis: [1,0,0]),
                                                               translation: [1,1,-1]), width: 1, height: 1)
        var held = Transform(rotation: simd_quatf(angle: 0.5, axis: [0,0,1]), translation: [1,1.1,-0.93])
        let result = try XCTUnwrap(wall.target(for: held, footprint: foot))
        XCTAssertEqual(result.translation.z, -0.949, accuracy: 0.0001)
        XCTAssertEqual(result.rotation.act([0,1,0]).y, 1, accuracy: 0.001)
        let reversed = BoardSurface(kind: .wall, extent: Transform(rotation: simd_quatf(angle: -.pi/2, axis: [1,0,0]),
                                                                   translation: [1,1,-1]), width: 1, height: 1)
        let other = try XCTUnwrap(reversed.target(for: held, footprint: foot))
        XCTAssertLessThan(simd_distance(other.translation, result.translation), 0.0001)
        XCTAssertEqual(other.rotation.act([0,0,1]).z, 1, accuracy: 0.0001)
        held.rotation = simd_quatf(angle: .pi, axis: [0,1,0])
        XCTAssertNil(wall.target(for: held, footprint: foot))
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
            if title != .gomoku { XCTAssertNotNil(YashiTokenIcon.icons[title]) }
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
    func testSnapSurvivesSmallReleaseDriftButRejectsLostSurfacesAndPullAway() {
        let foot = FreeBoardGeometry(title: .xiangqi, aspect: 9.6/10.6).footprint
        let flat = simd_quatf(angle: -.pi/2, axis: [1,0,0])
        for kind in [BoardSurface.Kind.wall, .floor, .table] {
            let normal: SIMD3<Float> = kind == .wall ? [0,0,1] : [0,1,0]
            let surface = BoardSurface(kind: kind, extent: .init(rotation: kind == .wall ? flat.inverse : Transform().rotation),
                                       width: 2, height: 2)
            let id = UUID()
            let board = Entity()
            let snap = BoardPlacement(footprint: foot, surfaces: [id: surface])
            let held = Transform(rotation: kind == .wall ? Transform().rotation : flat,
                                 translation: normal * (foot.footDepth + 0.178))
            for planeDrift in [false, true] {
                board.transform = held
                snap.begin(board)
                XCTAssertTrue(snap.preview.isEnabled)
                snap.release(cancelled: false)
                var refined = surface.extent
                if planeDrift {
                    refined.translation -= normal * 0.003
                    snap.setSurface(.init(kind: kind, extent: refined, width: 2, height: 2), id: id)
                } else {
                    board.position += normal * 0.003
                    snap.update(board)
                }
                snap.end(board)
                XCTAssertLessThan(simd_distance(board.position, refined.translation + normal * foot.footDepth), 0.0001)
                snap.setSurface(surface, id: id)
            }
            board.transform = held
            snap.begin(board)
            board.position += normal * 0.003
            snap.update(board)
            XCTAssertTrue(snap.preview.isEnabled)
            board.position += normal * 0.06
            snap.update(board)
            XCTAssertFalse(snap.preview.isEnabled)
            snap.release(cancelled: false)
            let away = board.position
            snap.end(board)
            XCTAssertEqual(board.position, away)
            board.transform = held
            snap.begin(board)
            snap.release(cancelled: false)
            snap.setSurface(nil, id: id)
            snap.setSurface(surface, id: id)
            snap.end(board)
            XCTAssertEqual(board.position, held.translation)
            snap.begin(board)
            snap.release(cancelled: false)
            board.position += normal * 0.07
            let pulled = board.position
            snap.end(board)
            XCTAssertEqual(board.position, pulled)
        }
    }

    @MainActor
    func testInterruptedSensingClearsCandidatesAndRetriesWithoutPrompting() async {
        let foot = FreeBoardGeometry(title: .go, aspect: 1).footprint
        let snap = BoardPlacement(footprint: foot)
        let board = Entity()
        board.transform = Transform(rotation: simd_quatf(angle: -.pi/2, axis: [1,0,0]),
                                    translation: [0,foot.footDepth,0])
        var attempts: [Bool] = []
        var delays: [Int] = []
        await snap.monitor { prompt in
            attempts.append(prompt)
            snap.setSurface(.init(kind: .floor, extent: .identity, width: 2, height: 2), id: UUID())
            snap.begin(board)
            XCTAssertTrue(snap.preview.isEnabled)
            return attempts.count < 7
        } wait: { delay in
            delays.append(delay)
            XCTAssertFalse(snap.preview.isEnabled)
            snap.update(board)
            XCTAssertFalse(snap.preview.isEnabled)
        }
        XCTAssertEqual(attempts, [true, false, false, false, false, false, false])
        XCTAssertEqual(delays, [1,2,4,8,15,15])
        XCTAssertFalse(snap.preview.isEnabled)
        await snap.monitor { _ in true } wait: { delay in
            XCTAssertEqual(delay, 1)
            snap.stop()
        }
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
    func testRaisedPiecesDoNotInterceptSightLinesToAdjacentLandings() {
        // Trace from a landing on the wood towards the eye. Compute where
        // the ray crosses the selected piece's button plane, in grid points.
        func projected(_ target: CGPoint, on geometry: FreeBoardGeometry, height: CGFloat) -> CGPoint {
            let rig = FreeBoardRig(geometry: geometry)
            rig.place(head: matrix_identity_float4x4)
            let eye = rig.root.convert(position: .zero, from: rig.world)
            let fraction = height * CGFloat(geometry.unit / (eye.z - geometry.playHeight))
            let x = geometry.size.width / 2 + CGFloat(eye.x / geometry.unit)
            let y = geometry.size.height / 2 - CGFloat(eye.y / geometry.unit)
            return CGPoint(x: target.x + (x - target.x) * fraction, y: target.y + (y - target.y) * fraction)
        }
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
            XCTAssertEqual(lifted.depth(1) - profile.depth(1), YashiPiece.lift, accuracy: 0.001)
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
        XCTAssertLessThan(reach / drop, 2.25)
        let game = ChessGame()
        for row in [6, 7] {
            let limit = ChessBodyTargets.clearance(at: .init(row: row, column: 4), in: game, destinations: [])
            XCTAssertLessThan(limit, 0.3, "Both the king and its pawn must leave the other selectable")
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
            }) { head.matrix }
            XCTAssertEqual(samples, 2)
            XCTAssertEqual(rig.root.position.x, eye.x, accuracy: 0.001)
            XCTAssertLessThan(rig.root.position.y, eye.y - 0.1)
            XCTAssertEqual(rig.root.position.z, eye.z - (title == .chess ? 0.61 : 0.63), accuracy: 0.001)
            // Reset to the moved controls without adopting window pitch.
            rig.place(head: head.matrix, controls: eye + SIMD3(-1, -0.25, -1))
            let delta = rig.root.position - eye
            XCTAssertEqual(delta.x, delta.z, accuracy: 0.001)
            XCTAssertLessThan(delta.x, 0)
            XCTAssertEqual(rig.root.orientation.act([0,0,1]).y, 1, accuracy: 0.001)
        }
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
    func testUndersideMeetsTableForEveryGame() async {
        let variants: [(BoardTitle, CGFloat, YashiOutline?)] = [
            (.go, 1, nil), (.gomoku, 1, nil), (.chess, 1, nil), (.xiangqi, 9.6 / 10.6, nil),
            (.star, 0.875, .star), (.junqi, 1, .cross), (.junqi, 0.76, nil)
        ]
        for (title, aspect, outline) in variants {
            let layer = await YashiModelLayer.atelierLayer(goban: title == .go)
            let layout = YashiLayout(size, pose: .spectator, title: title, aspect: aspect, covered: false)
            let margin = title == .chess ? layout.span * 0.32 / 8.64 : 0
            let interior = CGSize(width: layout.span * aspect - 2 * margin, height: layout.span - 2 * margin)
            layer.display([], in: interior, margin: margin, outline: outline)
            let bottom = layer.visualBounds(relativeTo: layer).min.z
            XCTAssertEqual(bottom, -Float(layout.inset), accuracy: 0.01, title.rawValue)
        }
    }

    @MainActor
    func testGobanRestsOnFeetAndClearsBowls() {
        for size in [CGSize(width: 780, height: 490), CGSize(width: 1510, height: 904)] {
            for inclination in [0.0, 1, 12, 30, 43, 45] {
                for bearing in -180...180 {
                    let pose = YashiPose(yaw: Double(bearing), zoom: 1, goInclination: inclination)
                    let layout = YashiLayout(size, pose: pose, title: .go, aspect: 1, covered: false)
                    let yaw = pose.yaw * .pi / 180
                    let tip = inclination * .pi / 180
                    let radius = (abs(cos(yaw)) + abs(sin(yaw))) * layout.span / 2
                    let foot = radius * 0.85 + layout.span * 0.04
                    XCTAssertEqual(layout.angle, YashiPose.desktopPitch - inclination, accuracy: 0.001)
                    XCTAssertEqual(layout.distance + layout.supportHeight, layout.extent * 0.365, accuracy: 0.001)
                    XCTAssertGreaterThanOrEqual(layout.supportHeight + 0.001, foot * sin(tip))
                    if inclination == 0 { XCTAssertEqual(layout.supportHeight, 0, accuracy: 0.001) }
                    // The corner cell extends from the rim to 1.3 grid steps.
                    let far = radius * (1 - 1.3 / 19.6)
                    let pitch = layout.angle * .pi / 180
                    let centerDepth = layout.lift + layout.inset * cos(pitch)
                    XCTAssertGreaterThan(centerDepth - far * sin(pitch), 0)
                    XCTAssertLessThan(centerDepth + far * sin(pitch), layout.controlDepth)
                    let nearEdge = layout.distance + radius * cos(pitch) - layout.inset * sin(pitch)
                    let toolTop = size.height / 2 + 51 + layout.toolOffset - 43
                    XCTAssertLessThan(nearEdge, toolTop)
                    XCTAssertLessThan(radius, layout.bowlX - layout.bowlWidth / 2)
                    XCTAssertLessThan(layout.bowlX + layout.bowlWidth / 2, layout.deskWidth / 2)
                    XCTAssertLessThan(radius + abs(layout.deskCenter), layout.deskDepth / 2)
                    XCTAssertGreaterThan(layout.controlDepth, layout.lift + layout.deskDepth / 2 + layout.deskCenter)
                }
            }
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

    @MainActor
    func testTableBoundsAtAllBearings() {
        for size in [CGSize(width: 780, height: 490), CGSize(width: 1510, height: 904)] {
            for degrees in 27...51 {
                let pitch = Double(degrees)
                for bearing in -180...180 {
                    let pose = YashiPose(pitch: pitch, yaw: Double(bearing), zoom: 1)
                    let layout = YashiLayout(size, pose: pose, title: .gomoku, aspect: 1, covered: false)
                    let theta = pose.yaw * .pi / 180
                    let x = layout.bowlX, y = layout.bowlY, r = layout.bowlWidth * 0.5
                    let half = layout.span * 0.5
                    // Transform either bowl into board space and find the nearest edge or corner.
                    let dx = max(0, abs(x * cos(theta) + y * sin(theta)) - half)
                    let dy = max(0, abs(y * cos(theta) - x * sin(theta)) - half)
                    XCTAssertGreaterThan(hypot(dx, dy), r)
                    XCTAssertGreaterThan(layout.controlDepth, layout.lift + layout.deskDepth / 2 + layout.deskCenter)
                    XCTAssertLessThan(x + r, layout.deskWidth * 0.5)
                    XCTAssertLessThan(y + r + abs(layout.deskCenter), layout.deskDepth * 0.5)
                    let radius = half * (abs(sin(theta)) + abs(cos(theta)))
                    let footprint = radius * sin(pitch * .pi / 180)
                    XCTAssertLessThan(footprint + abs(layout.deskCenter), layout.deskDepth * 0.5)
                    XCTAssertLessThan(radius * cos(pitch * .pi / 180), layout.extent * 0.397)
                    XCTAssertLessThan(radius * cos(pitch * .pi / 180), layout.supportHeight)
                    XCTAssertLessThanOrEqual(layout.deskWidth, size.width)
                    var small = pose
                    small.zoom = 0.75
                    let smaller = YashiLayout(size, pose: small, title: .gomoku, aspect: 1, covered: false)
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
            XCTAssertEqual(layout.angle, title == .go ? YashiPose.desktopPitch : title == .chess ? 37 : pose.pitch)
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
