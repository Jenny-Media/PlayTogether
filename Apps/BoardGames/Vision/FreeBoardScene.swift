import ARKit
import BoardKit
import GomokuCore
import StarCore
import RealityKit
import SwiftUI

/// Use the same local grid and silhouette on every device. Only this rig
/// converts drawing units to metres and adds manipulable rails.
struct FreeBoardGeometry: Hashable {
    let title: BoardTitle
    let aspect: CGFloat
    var size: CGSize {
        let width: CGFloat = title == .xiangqi ? 960 : 1080
        return CGSize(width: width, height: width / aspect)
    }
    var width: Float { min(0.46, 0.54 * Float(aspect)) }
    var unit: Float { width / Float(size.width) }
    // Number the pale face beyond the raised back ranks. Keep the original
    // playable rectangle centered so no coordinate, drag or gaze target moves.
    var fileBand: CGFloat { title == .xiangqi ? size.width / 9.6 * 0.80 : 0 }
    var faceHeight: CGFloat { size.height + 2 * fileBand }
    var height: Float { Float(faceHeight) * unit }
    var rim: Float { 0.025 }
    var depth: Float { width * 0.096 }
    var back: Float { depth + 0.002 }
    var margin: CGFloat { title == .chess ? size.width * 0.32 / 8.64 : 0 }
    var field: CGSize { CGSize(width: size.width - 2 * margin, height: size.height - 2 * margin) }
    var fullHeight: Float { height + 2 * rim }

    // Keep taps, previews and empty destinations on the wood at every
    // viewing angle. Separate only enough to avoid depth fighting.
    var gridHeight: Float { 0.0003 }
    var playHeight: Float { gridHeight + 0.0001 }
}

/// Remember the adjustment from the starting pose, never a world anchor.
/// Reopening at another seat or with a moved window uses the new reference.
struct FreeBoardPose {
    let geometry: FreeBoardGeometry
    let adjustment: Transform

    init(geometry: FreeBoardGeometry, origin: Transform, current: Transform) {
        self.geometry = geometry
        let inverse = origin.rotation.inverse
        adjustment = Transform(scale: current.scale, rotation: inverse * current.rotation,
                               translation: inverse.act(current.translation - origin.translation))
    }

    func restored(for board: FreeBoardGeometry, origin: Transform, eye: SIMD3<Float>) -> Transform? {
        let scale = adjustment.scale
        guard geometry == board, (0.5...2).contains(scale.x), (0.5...2).contains(scale.y),
              (0.5...2).contains(scale.z), (0.99...1.01).contains(adjustment.rotation.length) else { return nil }
        let center = origin.translation + origin.rotation.act(adjustment.translation)
        let delta = center - eye
        // Keep the centre in front of the wearer and within easy reach.
        // Check the nearest point as well, particularly for enlarged boards.
        let forward = origin.rotation.act([0, 1, 0])
        let distance = length(delta)
        guard (0.35...1.25).contains(distance), dot(delta, forward) > 0.6 * distance else { return nil }
        let rotation = origin.rotation * adjustment.rotation.normalized
        let localEye = rotation.inverse.act(-delta)
        // Include the felt feet and the tallest lifted piece. The chess
        // king reaches (1.60 × 0.72 + 0.01 + 0.11) / 8.64 of the width.
        let x = board.width / 2 + board.rim, y = board.fullHeight / 2
        let lower = SIMD3(-x, -y, -board.back - 0.005) * scale
        let front = board.width * (board.title == .chess ? 0.15 : 0.10)
        let upper = SIMD3(x, y, front) * scale
        let closest = simd_clamp(localEye, lower, upper)
        guard length(localEye - closest) >= 0.22 else { return nil }
        return Transform(scale: scale, rotation: rotation, translation: center)
    }
}

/// The mesh, visible grid and touch targets share this single transform.
/// Coordinates are local to this device, even for a networked game.
@MainActor final class FreeBoardRig: ObservableObject {
    let geometry: FreeBoardGeometry
    let root = Entity()
    let grips = Entity()
    let heldEdge = Entity()
    let underside = Entity()
    var models: YashiModelLayer?
    var subscriptions = [EventSubscription]()
    let world = Entity()
    // Motion belongs to this intermediate node, never the saved gameplay pose.
    let carrier = Entity()
    private(set) var eye: SIMD3<Float>?
    private var tracking: (session: ARKitSession, provider: WorldTrackingProvider)?
    private weak var strip: ViewAttachmentEntity?
    private var stripPose: simd_float4x4?
    private var stripSize = SIMD3<Float>.zero
    private enum StripEdge { case below, above, left, right }
    private var stripEdge = StripEdge.below
    private var transfer: AnimationPlaybackController?
    static let transferDuration = 0.49
    let placement: BoardPlacement
    private var origin: Transform?
    private var clearedPose: simd_float4x4?

    var savedPose: FreeBoardPose? {
        guard let origin, root.isEnabled, !placement.holding, root.transform.matrix != clearedPose else { return nil }
        return FreeBoardPose(geometry: geometry, origin: origin, current: root.transform)
    }

    init(geometry: FreeBoardGeometry) {
        self.geometry = geometry
        placement = BoardPlacement(width: geometry.width + 2 * geometry.rim, height: geometry.fullHeight)
        root.isEnabled = false
        world.addChild(root)
        root.addChild(carrier)
        carrier.addChild(placement.content)
        placement.content.addChild(grips)
        placement.content.addChild(heldEdge)
        placement.content.addChild(underside)
        let w = geometry.width, h = geometry.height, r = geometry.rim
        // Only the outside rails redirect gestures. No collision surface on
        // the parent can intercept a piece tap or a drag across the river.
        let walnut = YashiCraft.finish(UIColor(red: 0.32, green: 0.17, blue: 0.09, alpha: 1),
                                       roughness: 0.4, wood: true)
        var hover = HoverEffectComponent.HighlightHoverEffectStyle.default
        hover.strength = 0.24
        let gold = UnlitMaterial(color: .init(red: 1, green: 0.79, blue: 0.38, alpha: 1))
        func rail(_ size: SIMD3<Float>, _ center: SIMD3<Float>) {
            let grip = ModelEntity(mesh: .generateBox(size: size, cornerRadius: 0.004), materials: [walnut])
            grip.position = center
            grip.components.set(CollisionComponent(shapes: [.generateBox(size: size)]))
            grip.components.set(InputTargetComponent())
            grip.components.set(HoverEffectComponent(.highlight(hover)))
            grip.components.set(ManipulationComponent.HitTarget(redirectedEntity: root))
            grips.addChild(grip)

            // One continuous line on either face signals that the entire
            // board is in hand. These inlays never intercept input.
            let line: Float = 0.002
            let span: SIMD3<Float> = size.x > size.y ? [w+r+line, line, line] : [line, h+r+line, line]
            let mesh = MeshResource.generateBox(size: span, cornerRadius: line / 2)
            for z: Float in [0.001, -geometry.back] {
                let inlay = ModelEntity(mesh: mesh, materials: [gold])
                inlay.position = [center.x, center.y, z]
                heldEdge.addChild(inlay)
            }
        }
        let depth = geometry.depth
        for direction: Float in [-1, 1] {
            rail([w + 2*r, r, depth], [0, direction * (h + r) / 2, 0.001 - depth/2])
            rail([r, h, depth], [direction * (w + r) / 2, 0, 0.001 - depth/2])
        }
        finishBack()
        lock(false)
    }

    func lock(_ locked: Bool, holding: Bool = false) {
        heldEdge.isEnabled = holding && !locked
        if locked {
            placement.cancel()
            root.components.remove(ManipulationComponent.self)
        } else if !root.components.has(ManipulationComponent.self) {
            var manipulation = ManipulationComponent()
            manipulation.releaseBehavior = .stay
            manipulation.dynamics.translationBehavior = .unconstrained
            manipulation.dynamics.primaryRotationBehavior = .unconstrained
            manipulation.dynamics.secondaryRotationBehavior = .unconstrained
            manipulation.dynamics.scalingBehavior = .unconstrained
            manipulation.dynamics.inertia = .zero
            root.components.set(manipulation)
        }
        for grip in grips.children where grip.components[InputTargetComponent.self]?.isEnabled == locked {
            grip.components[InputTargetComponent.self]?.isEnabled = !locked
        }
    }

    static func usable(_ head: simd_float4x4) -> Bool {
        let p = head.columns.3
        let back = head.columns.2
        return p.x.isFinite && p.y.isFinite && p.z.isFinite &&
            back.x.isFinite && back.z.isFinite && hypot(back.x, back.z) > 0.001 &&
            head != matrix_identity_float4x4
    }

    // Put the board on the line of sight to the window, just below
    // its controls. Looking at a button off-centre must not steer it.
    // Only the initial pose and an explicit reset use this reference.
    private func startingPose(head: simd_float4x4, controls: SIMD3<Float>?) -> Transform {
        let p = head.columns.3
        let eye = SIMD3(p.x, p.y, p.z)
        let chess = geometry.title == .chess
        // A slightly steeper sight line separates the chess heads from the
        // squares behind them. Keep the bound in ChessBodyTargets in sync.
        var drop: Float = chess ? 0.46 : 0.34
        let reach: Float = chess ? 0.55 : 0.63
        var back = SIMD3(head.columns.2.x, 0, head.columns.2.z)
        if let controls {
            let delta = eye - controls
            let distance = hypot(delta.x, delta.z)
            if delta.y.isFinite, distance.isFinite, distance > 0.15 {
                back = delta
                // Leave room above the far edge when the window sits low.
                drop = max(drop, min(0.48, delta.y / distance * (reach + geometry.fullHeight / 2) + 0.15))
            }
        }
        let facing = simd_quatf(angle: atan2(back.x, back.z), axis: [0,1,0])
        return Transform(rotation: facing * simd_quatf(angle: -.pi/2, axis: [1,0,0]),
                         translation: eye + facing.act([0, -drop, -reach]))
    }

    func place(head: simd_float4x4, controls: SIMD3<Float>? = nil, returning: FreeBoardPose? = nil) {
        let start = startingPose(head: head, controls: controls)
        origin = start
        clearedPose = nil
        let p = head.columns.3
        self.eye = [p.x, p.y, p.z]
        stripPose = nil
        stripEdge = .below
        let restored = returning?.restored(for: geometry, origin: start, eye: [p.x, p.y, p.z])
        root.transform = restored ?? start
        #if DEBUG && targetEnvironment(simulator)
        // Reproducible oblique view of the real board for the capture harness.
        // Rotate about the eye only in this isolated fixture, never a live game.
        if restored == nil, BoardAccess.isolatedHostFixture, let scene = ProcessInfo.processInfo.environment["YASHI_SCENE"],
           (scene.hasSuffix("Tilt") || ["xiangqiHeld", "xiangqiBack"].contains(scene)) {
            let center = head.columns.3
            let eye = SIMD3(center.x, center.y, center.z)
            let axis = root.orientation.act([1,0,0])
            // Look farther down at the lower chess board to include its controls.
            let tilt = simd_quatf(angle: geometry.title == .chess ? .pi * 0.225 : .pi / 6, axis: axis)
            root.position = eye + tilt.act(root.position - eye)
            root.orientation = tilt * root.orientation
            if scene == "xiangqiBack" {
                root.orientation *= simd_quatf(angle: .pi / 7, axis: [1,0,0]) * simd_quatf(angle: .pi, axis: [0,1,0])
            }
        }
        #endif
        root.isEnabled = true
    }

    // Never parent the board to a head anchor. Its local coordinates
    // would rotate both the board and the reach offset with head pitch.
    func placeWhenReady(controls: (() -> SIMD3<Float>?)? = nil, returning: FreeBoardPose? = nil,
                        sample: () async -> simd_float4x4?) async {
        let initial = root.transform.matrix
        // On a failed reset, ignore the old pose while still allowing
        // subsequent manual adjustments against the last tracked origin.
        clearedPose = initial
        // Wait for the window before sampling the wearer. Check both poses
        // together at placement time, without sleeping after the head sample.
        if let controls {
            for _ in 0..<15 {
                if controls() != nil { break }
                do { try await Task.sleep(for: .milliseconds(20)) } catch { return }
            }
        }
        for _ in 0..<3 {
            guard !Task.isCancelled, root.transform.matrix == initial, !placement.holding else { return }
            let head = await sample()
            guard !Task.isCancelled, root.transform.matrix == initial, !placement.holding else { return }
            if let head, Self.usable(head) {
                place(head: head, controls: controls?(), returning: returning)
                return
            }
        }
    }

    private func currentHead() -> simd_float4x4? {
        guard let provider = tracking?.provider, provider.state == .running,
              let anchor = provider.queryDeviceAnchor(atTimestamp: CACurrentMediaTime()),
              anchor.isTracked, Self.usable(anchor.originFromAnchorTransform) else { return nil }
        return anchor.originFromAnchorTransform
    }

    private var currentEye: SIMD3<Float>? {
        guard let p = currentHead()?.columns.3 else { return nil }
        return [p.x, p.y, p.z]
    }

    func stopTracking() {
        tracking?.session.stop()
        tracking = nil
    }

    // Keep one provider for the lifetime of this board. Only the controls
    // follow the viewer. The board and the saved seat reference stay fixed.
    func trackedHead() async -> simd_float4x4? {
        guard !Task.isCancelled, WorldTrackingProvider.isSupported else { return nil }
        if let head = currentHead() { return head }
        stopTracking()
        let session = ARKitSession(), provider = WorldTrackingProvider()
        tracking = (session, provider)
        do {
            try await session.run([provider])
            for _ in 0..<35 {
                try Task.checkCancellation()
                if let head = currentHead() { return head }
                try await Task.sleep(for: .milliseconds(30))
            }
        } catch {
            if tracking?.session === session { stopTracking() }
            try? await Task.sleep(for: .milliseconds(250))
        }
        return nil
    }

    // This runs in the placement task, so Reset and closing the scene cancel
    // it before starting a new session. A paused provider can resume itself.
    // Restarting tracking must never move the board or replace its saved pose.
    func maintainTracking() async {
        var delay = 1
        while !Task.isCancelled {
            do { try await Task.sleep(for: .seconds(delay)) } catch { return }
            guard world.isEnabled else { continue }
            if let provider = tracking?.provider, provider.state != .stopped {
                delay = 1
                continue
            }
            let head = await trackedHead()
            delay = head == nil ? min(delay * 2, 8) : 1
        }
    }

    // Use the window centre as the visual origin of an explicit mode switch.
    // A stale window or a board behind the wearer must never fly through them.
    func windowTransform(_ window: SIMD3<Float>?, eye: SIMD3<Float>?) -> Transform? {
        guard let eye, let window, let origin, root.isEnabled, !placement.holding else { return nil }
        let delta = window - eye
        let direction = origin.rotation.act([0, 1, 0])
        let distance = length(delta)
        guard (0.45...3).contains(distance), dot(direction, delta) > 0.55 * distance,
              dot(root.position - eye, direction) > 0.26,
              (0.45...2.1).contains(root.scale.x) else { return nil }
        let upright = BoardAlignment.vertical.orientation(from: origin.rotation)
        let start = Transform(scale: .init(repeating: min(1, distance * 0.66)),
                              rotation: upright, translation: eye + delta * 0.94)
        // Bound the whole rotating board along its path, including pieces.
        // If the viewer moved into the path, switch immediately without motion.
        let path = start.translation - root.position
        let t = simd_clamp(dot(eye - root.position, path) / max(0.000001, length_squared(path)), 0, 1)
        let radius = length(SIMD3(geometry.width / 2 + geometry.rim, geometry.fullHeight / 2,
                                 max(geometry.back + 0.005, geometry.width * 0.15)))
        let scale = max(root.scale.max(), start.scale.x)
        guard length(root.position + t * path - eye) > radius * scale + 0.10 else { return nil }
        return Transform(matrix: root.transform.matrix.inverse * start.matrix)
    }

    func beginTransfer(toWindow: Bool, window: SIMD3<Float>?) -> Bool {
        guard root.scene != nil, let upright = windowTransform(window, eye: currentEye) else { return false }
        placement.cancel()
        transfer?.stop()
        carrier.transform = toWindow ? Transform() : upright
        transfer = carrier.move(to: toWindow ? upright : Transform(), relativeTo: root,
                                duration: Self.transferDuration, timingFunction: .easeInOut)
        return true
    }

    func finishTransfer() {
        transfer?.stop()
        transfer = nil
        carrier.transform = Transform()
    }

    // A small dead band keeps normal tracking noise from moving the controls.
    func updateViewpoint(_ position: SIMD3<Float>?) {
        if let eye, let position, length_squared(position - eye) < 0.012 * 0.012 { return }
        eye = position
        stripPose = nil
    }

    // Angular bounds still work when an enlarged board reaches past the
    // viewer. Switch edges before the controls would tuck under the wood.
    func stripTransform(board: Transform, size: SIMD3<Float>) -> Transform? {
        guard let eye, size.x > 0, size.y > 0 else { return nil }
        let delta = board.translation - eye
        let distance = length(delta)
        guard distance.isFinite, distance > 0.2 else { return nil }
        let normal = -delta / distance
        let tangent = cross(SIMD3<Float>(0, 1, 0), normal)
        let right = length_squared(tangent) > 0.001 ? normalize(tangent) : SIMD3<Float>(1, 0, 0)
        let up = normalize(cross(normal, right))
        var below: Float = 0, above: Float = 0, left: Float = 0, rightEdge: Float = 0
        for x: Float in [-1, 1] {
            for y: Float in [-1, 1] {
                for z: Float in [-geometry.back - 0.005, geometry.width * (geometry.title == .chess ? 0.15 : 0.10)] {
                    let corner = SIMD3(x * (geometry.width / 2 + geometry.rim), y * geometry.fullHeight / 2, z)
                    let offset = board.rotation.act(board.scale * corner)
                    let depth = distance - dot(offset, normal)
                    let angle = atan2(dot(offset, up), depth)
                    let side = atan2(dot(offset, right), depth)
                    below = max(below, -angle)
                    above = max(above, angle)
                    left = max(left, -side)
                    rightEdge = max(rightEdge, side)
                }
            }
        }
        let reach = min(1.3, max(0.55, distance))
        let scale = min(0.49 / size.x, 0.086 / size.y) * reach
        let gap = 0.026 + atan(size.y * scale / (2 * reach))
        // A side placement must clear the whole billboard as it turns.
        let sideGap = 0.026 + atan(hypot(size.x, size.y) * scale / (2 * reach))
        let down = asin(simd_clamp(normal.y, -1, 1))
        let lower = down + below + gap, upper = above - down + gap
        // When both edges are steep, move sideways before the nearer edge
        // changes at eye level. Require 8° more clearance to move back.
        let limit: Float = 72 * .pi / 180
        let margin: Float = 8 * .pi / 180
        let onSide = stripEdge == .left || stripEdge == .right
        let crowded = min(lower, upper) > limit - (onSide ? 2 : 1) * margin
        let ray: SIMD3<Float>
        if crowded && min(left, rightEdge) + sideGap <= limit {
            let keepLeft = stripEdge == .left && left + sideGap <= limit
            let keepRight = stripEdge == .right && rightEdge + sideGap <= limit
            if !keepLeft && !keepRight { stripEdge = left < rightEdge ? .left : .right }
            let angle = stripEdge == .left ? -left - sideGap : rightEdge + sideGap
            ray = -normal * cos(angle) + right * sin(angle)
        } else if lower <= (stripEdge == .above ? limit - margin : limit) {
            stripEdge = .below
            ray = -normal * cos(below + gap) - up * sin(below + gap)
        } else if upper <= (stripEdge == .below ? limit - margin : limit) {
            stripEdge = .above
            ray = -normal * cos(above + gap) + up * sin(above + gap)
        } else {
            // No clear edge. The full controls remain in the game window.
            return nil
        }
        let across = normalize(cross(SIMD3<Float>(0, 1, 0), -ray))
        let facing = simd_quatf(simd_float3x3(columns: (across, cross(-ray, across), -ray)))
        return Transform(scale: SIMD3(repeating: scale), rotation: facing, translation: eye + ray * reach)
    }

    func installStrip(_ attachment: ViewAttachmentEntity) {
        if strip !== attachment {
            strip?.removeFromParent()
            strip = attachment
            stripPose = nil
            world.addChild(attachment)
            attachment.components.set(BillboardComponent())
        }
        updateStrip()
    }

    func updateStrip() {
        guard let strip else { return }
        let pose = placement.content.transformMatrix(relativeTo: world)
        let size = strip.attachment.bounds.extents
        guard root.isEnabled, transfer == nil else {
            if strip.isEnabled { strip.isEnabled = false }
            return
        }
        updateViewpoint(currentEye)
        guard eye != nil else {
            if strip.isEnabled { strip.isEnabled = false }
            return
        }
        if stripPose != pose || stripSize != size {
            guard let transform = stripTransform(board: Transform(matrix: pose), size: size) else {
                if strip.isEnabled { strip.isEnabled = false }
                return
            }
            strip.transform = transform
            stripPose = pose
            stripSize = size
        }
        if !strip.isEnabled { strip.isEnabled = true }
    }

    func attach(_ entity: ViewAttachmentEntity, height: Float) {
        if entity.parent !== placement.content { placement.content.addChild(entity) }
        let width = entity.attachment.bounds.extents.x
        if width > 0 { entity.scale = .init(repeating: geometry.width / width) }
        entity.position.z = height
    }
}

struct FreeBoardScene: View {
    @Environment(FreeBoardSpace.self) private var space
    // A dismissed scene may still render during its exit animation. Its
    // presentation value belongs to that scene, even after a game change.
    let owner: UUID?

    var body: some View {
        if let owner, space.owner == owner, let frame = space.board {
            let position = frame.inputs.position
            let geometry = FreeBoardGeometry(title: position.title, aspect: position.boardAspect)
            FreeBoardView(owner: owner, frame: frame, geometry: geometry)
                .id(geometry)
                .id(owner)
                .onDisappear { space.didClose(owner) }
        }
    }
}

private struct FreeBoardView: View {
    @Environment(FreeBoardSpace.self) private var space
    @Environment(\.dismissImmersiveSpace) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var rig: FreeBoardRig
    let owner: UUID
    let frame: FreeBoardFrame

    init(owner: UUID, frame: FreeBoardFrame, geometry: FreeBoardGeometry) {
        self.owner = owner
        self.frame = frame
        _rig = StateObject(wrappedValue: FreeBoardRig(geometry: geometry))
    }

    @State private var projection = FreePieceProjection()
    @State private var moving = false
    @State private var placed = false
    @State private var entering = false
    @Environment(\.scenePhase) private var phase

    var body: some View {
        let geometry = rig.geometry
        let size = geometry.size
        let pieces = projection.pieces
        let visible = !space.covered && phase == .active && space.board != nil
        let transferring = entering || space.returning
        RealityView { content, attachments in
            // Establish the hierarchy before the asynchronous model load. The
            // system can already be measuring the SwiftUI attachments then.
            content.add(rig.world)
            content.add(YashiCraft.windowLight())
            if let grid = attachments.entity(for: "grid") { rig.attach(grid, height: geometry.gridHeight) }
            if let play = attachments.entity(for: "play") { rig.attach(play, height: geometry.playHeight) }
            if let strip = attachments.entity(for: "strip") { rig.installStrip(strip) }
            let models = await YashiModelLayer.atelierLayer(goban: geometry.title == .go)
            models.scale = .init(repeating: geometry.unit)
            rig.models = models
            rig.placement.content.addChild(models)
            rig.subscriptions = [
                content.subscribe(to: SceneEvents.Update.self) { [weak currentRig = rig] _ in
                    currentRig?.updateStrip()
                },
                content.subscribe(to: ManipulationEvents.WillBegin.self, on: rig.root) { event in
                    moving = true
                    rig.placement.begin(event.entity, automatic: space.automaticAlignment)
                },
                content.subscribe(to: ManipulationEvents.DidUpdateTransform.self, on: rig.root) { event in
                    rig.placement.update(event.entity)
                },
                content.subscribe(to: ManipulationEvents.WillRelease.self, on: rig.root) { event in
                    rig.placement.release(cancelled: event.wasCancelled)
                },
                content.subscribe(to: ManipulationEvents.WillEnd.self, on: rig.root) { event in
                    rig.placement.end(event.entity)
                    moving = false
                }
            ]
        } update: { _, attachments in
            rig.world.isEnabled = visible
            rig.lock(space.locked || transferring, holding: visible && moving)
            if let strip = attachments.entity(for: "strip") { rig.installStrip(strip) }
            rig.models?.display(pieces, in: geometry.field, margin: geometry.margin,
                                extraHeight: 2 * geometry.fileBand)
            if let grid = attachments.entity(for: "grid") {
                rig.attach(grid, height: geometry.gridHeight)
            }
            if let surface = attachments.entity(for: "play") {
                rig.attach(surface, height: geometry.playHeight)
            }
        } attachments: {
            // The strip can be the only interactive attachment for a spectator.
            // Mount it in its final pose, after the scene can accept input.
            if placed && space.opened {
                Attachment(id: "strip") {
                    FreeBoardStrip(owner: owner, frame: frame)
                        .environment(space)
                        .environment(\.locale, space.locale)
                        .allowsHitTesting(visible && !moving && !transferring)
                }
            }
            Attachment(id: "grid") {
                FreeBoardFace(inputs: frame.inputs, geometry: geometry)
                    .frame(width: size.width, height: geometry.faceHeight)
                    .overlay {
                        YashiContactShadows(pieces: pieces)
                            .frame(width: geometry.field.width, height: geometry.field.height)
                    }
                    .environment(\.locale, space.locale)
                    .allowsHitTesting(false).accessibilityHidden(true)
            }
            Attachment(id: "play") {
                frame.surface
                    .frame(width: size.width, height: size.height)
                    .environment(\.locale, space.locale)
                    .environment(\.freeBoardOverlay, true)
                    .environment(\.yashiAngled, true)
                    .id(moving)
                    .allowsHitTesting(visible && !moving && !transferring)
                    .disabled(!visible || moving || transferring)
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("free-" + geometry.title.rawValue)
                    .environment(\.freeProjection, projection)
            }
        }
        .task(id: space.reset) {
            let request = space.reset
            rig.placement.cancel()
            #if DEBUG && targetEnvironment(simulator)
            if BoardAccess.isolatedHostFixture, ProcessInfo.processInfo.environment["YASHI_SCENE"] == "xiangqiHeld" {
                moving = true
            }
            #endif
            await rig.placeWhenReady(controls: { space.controlsPosition }, returning: space.returningPose) {
                await rig.trackedHead()
            }
            guard !Task.isCancelled, owner == space.owner, request == space.reset else { return }
            if rig.root.isEnabled {
                if !placed, space.enteringFromWindow, !reduceMotion,
                   rig.beginTransfer(toWindow: false, window: space.controlsPosition) {
                    entering = true
                    try? await Task.sleep(for: .seconds(FreeBoardRig.transferDuration))
                    rig.finishTransfer()
                    entering = false
                    guard !Task.isCancelled, owner == space.owner, request == space.reset else { return }
                }
                placed = true
                space.didPosition(owner, request: request, rig: rig)
                await rig.maintainTracking()
            } else {
                // Without a reliable origin, offer a retry in the match window.
                space.leave(owner, interrupted: true) { await dismiss() }
            }
        }
        .onChange(of: space.alignment) { _, request in
            guard let request, visible, space.canAlign, owner == space.owner else { return }
            rig.placement.align(rig.root, to: request.direction, animated: !reduceMotion)
        }
        .onChange(of: visible && !space.locked) { _, movable in
            if !movable { rig.placement.cancel() }
            if !movable { moving = false }
        }
        .onDisappear {
            moving = false
            rig.stopTracking()
            rig.subscriptions.removeAll()
            rig.finishTransfer()
            rig.placement.cancel()
        }
    }
}

/// The board surface and empty targets share the playing plane. Only
/// inscriptions and piece-specific feedback rise above the wood.
private struct FreeBoardFace: View {
    let inputs: FreeBoardInputs
    let geometry: FreeBoardGeometry

    var body: some View {
        let size = geometry.size
        switch inputs.position {
        case .xiangqi:
            XiangqiSurface(step: size.width / 9.6)
                .overlay {
                    VStack(spacing: 0) {
                        XiangqiFiles(flipped: inputs.flipped, top: true, spatial: true)
                            .frame(height: geometry.fileBand)
                        Spacer(minLength: 0)
                        XiangqiFiles(flipped: inputs.flipped, top: false, spatial: true)
                            .frame(height: geometry.fileBand)
                    }
                }
        case .go(let match): intersections(match.board.size.rawValue, goban: true)
        case .gomoku: intersections(GomokuGame.size, goban: false)
        case .chess:
            ChessSurface(grid: BoardGrid(rows: 8, columns: 8, style: .squares, size: geometry.field,
                                         flipped: inputs.flipped))
        case .star(let match):
            StarSurface(grid: StarBoard(size: size, clockwiseSteps: inputs.orientation),
                        orientation: inputs.orientation, game: match.board, showsCampNumbers: true)
                .background { Image(uiImage: YashiCraft.walnut).resizable() }
        case .junqi(let view):
            let rotation = view.board.displayRotation(viewer: view.viewer, flipped: inputs.flipped)
            JunqiSurface(grid: JunqiGrid(board: view.board, size: size, rotation: rotation))
                .background { Image(uiImage: YashiCraft.walnut).resizable() }
        }
    }

    @ViewBuilder private func intersections(_ n: Int, goban: Bool) -> some View {
        if case .detail(let sector) = inputs.focus {
            let region = YashiRegion(side: n, sector: sector, flipped: inputs.flipped)
            let grid = BoardGrid(rows: region.count, columns: region.count, style: .intersections, size: geometry.size)
            ZStack { YashiRegionSurface(region: region, grid: grid, goban: goban) }
        } else {
            let grid = BoardGrid(rows: n, columns: n, style: .intersections, size: geometry.size, flipped: inputs.flipped)
            if goban { GoSurface(grid: grid) }
            else { WoodSurface(grid: grid) }
        }
    }
}

private extension FreeBoardRig {
    // A single grain-matched back over the four rails and the bottom of
    // the square slab. Work in outward-facing coordinates on the reverse.
    func finishBack() {
        let w = geometry.width + 2 * geometry.rim - 0.005
        let h = geometry.height + 2 * geometry.rim - 0.005
        underside.orientation = simd_quatf(angle: .pi, axis: [0, 1, 0])
        underside.position.z = -geometry.back
        let border = YashiCraft.finish(.init(red: 0.26, green: 0.12, blue: 0.065, alpha: 1), roughness: 0.48)
        let backing = ModelEntity(mesh: .generateBox(size: [w,h,0.008], cornerRadius: 0.004), materials: [border])
        backing.position.z = -0.004
        underside.addChild(backing)

        var veneer = YashiCraft.finish(.white, roughness: 0.52, wood: true)
        if let texture = Self.backMap ?? YashiCraft.walnutMap { veneer.baseColor.texture = .init(texture) }
        let face = ModelEntity(mesh: .generatePlane(width: w-0.008, height: h-0.008, cornerRadius: 0.009),
                               materials: [veneer])
        face.position.z = 0.0003
        underside.addChild(face)

        let brass = YashiCraft.finish(.init(red: 0.82, green: 0.57, blue: 0.26, alpha: 1),
                                      roughness: 0.43, metal: true)
        let felt = YashiCraft.finish(.init(red: 0.09, green: 0.12, blue: 0.105, alpha: 1), roughness: 0.96)
        let socket = YashiCraft.turned([(0,0), (0.016,0), (0.016,0.001), (0.014,0.0025), (0,0.0025)], sides: 36)
        let pad = YashiCraft.turned([(0,0.002), (0.013,0.002), (0.013,0.004), (0.012,0.005), (0,0.005)], sides: 36)
        for x: Float in [-1, 1] {
            for y: Float in [-1, 1] {
                let foot = ModelEntity(mesh: socket, materials: [brass])
                foot.position = [x * (w/2 - 0.038), y * (h/2 - 0.038), 0]
                foot.addChild(ModelEntity(mesh: pad, materials: [felt]))
                underside.addChild(foot)
            }
        }
    }

    // Cache one continuous walnut texture, including the fine brass lines,
    // the corner key pattern and the same vermilion seal as the game shelf.
    static let backMap: TextureResource? = {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let size = CGSize(width: 1024, height: 1120)
        let image = UIGraphicsImageRenderer(size: size, format: format).image { renderer in
            let c = renderer.cgContext
            let bounds = CGRect(origin: .zero, size: size)
            YashiCraft.walnut.draw(in: bounds)
            let gold = UIColor(red: 0.94, green: 0.76, blue: 0.45, alpha: 0.87)
            gold.setStroke()
            c.setLineWidth(2)
            c.stroke(bounds.insetBy(dx: 18, dy: 18))
            c.translateBy(x: size.width/2, y: size.height/2)
            for x: CGFloat in [-1,1] {
                for y: CGFloat in [-1,1] {
                    c.saveGState()
                    c.scaleBy(x: x, y: y)
                    c.addLines(between: [CGPoint(x: 0,y: 529), CGPoint(x: 399,y: 529),
                                         CGPoint(x: 399,y: 447), CGPoint(x: 481,y: 447),
                                         CGPoint(x: 481,y: 0)])
                    c.strokePath()
                    c.stroke(CGRect(x: 378, y: 426, width: 42, height: 42))
                    c.restoreGState()
                }
            }
            for radius: CGFloat in [104, 96, 81] {
                c.setLineWidth(radius == 96 ? 4 : 2)
                c.strokeEllipse(in: CGRect(x: -radius, y: -radius, width: radius*2, height: radius*2))
            }
            let seal = UIBezierPath(roundedRect: CGRect(x: -52, y: -52, width: 104, height: 104), cornerRadius: 15)
            UIColor(red: 0.62, green: 0.17, blue: 0.09, alpha: 0.94).setFill()
            seal.fill()
            seal.stroke()
            let mark = NSAttributedString(string: "雅", attributes: [
                .font: UIFont(name: "Songti SC Bold", size: 84) ?? UIFont.systemFont(ofSize: 84, weight: .medium),
                .foregroundColor: UIColor(red: 1, green: 0.89, blue: 0.67, alpha: 1)
            ])
            mark.draw(at: CGPoint(x: -mark.size().width/2, y: -mark.size().height/2))
        }
        guard let cg = image.cgImage else { return nil }
        return try? TextureResource(image: cg, options: .init(semantic: .color))
    }()
}
