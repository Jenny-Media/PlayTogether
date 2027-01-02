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
    var fileBand: CGFloat { title == .xiangqi ? size.width / XiangqiFace.files * XiangqiFace.band : 0 }
    var faceHeight: CGFloat { size.height + 2 * fileBand }
    var height: Float { Float(faceHeight) * unit }
    var rim: Float { 0.025 }
    var depth: Float { width * 0.096 }
    var back: Float { depth + 0.002 }
    var margin: CGFloat { title == .chess ? size.width * 0.32 / 8.64 : 0 }
    var field: CGSize { CGSize(width: size.width - 2 * margin, height: size.height - 2 * margin) }
    var fullHeight: Float { height + 2 * rim }
    var railPoints: CGFloat { CGFloat(rim / unit) }
    var gridWidth: Float { width + 2 * rim }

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

/// Advance only when RealityKit can render. A delayed first frame must not
/// spend half of the flight budget while the new scene is being assembled.
struct BoardFlight {
    static let duration = 0.64
    let start: Transform
    let end: Transform
    var distanceRatio: Float = 1
    private(set) var elapsed: TimeInterval = 0

    var complete: Bool { elapsed >= Self.duration }

    mutating func advance(by interval: TimeInterval) -> Transform {
        if interval.isFinite {
            elapsed = min(Self.duration, elapsed + min(max(0, interval), 1.0 / 30))
        }
        guard !complete else { return end }
        let progress = Float(elapsed / Self.duration)
        let turn = progress * progress * (3 - 2 * progress)
        // The near end of the path looks much faster in perspective. Spend
        // more time there, without changing either endpoint or the path.
        let ratio = simd_clamp(distanceRatio, 0.5, 2.0)
        let t = turn * ratio / (1 - turn + turn * ratio)
        // Use one fraction for scale and translation. The clearance proof in
        // windowTransform bounds this entire straight, uniformly scaled path.
        return Transform(scale: start.scale + (end.scale - start.scale) * t,
                         rotation: simd_slerp(start.rotation, end.rotation, turn),
                         translation: start.translation + (end.translation - start.translation) * t)
    }
}


/// Only a fresh placement or reset has no window to retire. Reduce Motion
/// still needs the physical set to be ready before the window disappears.
enum FreeBoardEntry {
    case direct, stationary, animated

    // Window and immersive scenes must use the same motion policy in UI tests.
    @MainActor static func reducedMotion(_ system: Bool) -> Bool {
        #if DEBUG && targetEnvironment(simulator)
        if BoardAccess.isolatedHostFixture,
           let value = ProcessInfo.processInfo.environment["BOARD_TEST_REDUCE_MOTION"],
           let reduced = Bool(value) { return reduced }
        #endif
        return system
    }

    init(placed: Bool, fromWindow: Bool, reduceMotion: Bool) {
        if placed || !fromWindow { self = .direct }
        else { self = reduceMotion ? .stationary : .animated }
    }
}

/// Scene updates can arrive in a burst before the compositor has shown
/// the immersive content. Charge the reveal interval only while the actual
/// registered model is enabled, never against loading or hidden frames.
struct BoardReveal {
    let firstFrame: UInt64
    let enabledAt: ContinuousClock.Instant

    // Chess changes from profile illustrations to standing sculptures.
    // During scene activation the mesh pass can briefly drop behind the
    // window while its shadows remain in front. Warm the set within the
    // existing reveal interval, then require three fully opaque frames.
    func modelsReady(frame: UInt64, now: ContinuousClock.Instant) -> Bool {
        frame >= firstFrame + 3 && now >= enabledAt + .milliseconds(200)
    }

    func ready(frame: UInt64, now: ContinuousClock.Instant, opaqueSince: UInt64? = nil,
               stationary: Bool = false) -> Bool {
        // A cut exposes the entire tabletop immediately. Keep the window
        // through the late mesh refresh (~450 ms in the six-game recordings)
        // that normally happens during flight. Frame count alone can race it.
        let minimum: Duration = stationary ? .milliseconds(535) : .milliseconds(280)
        return frame >= (opaqueSince ?? firstFrame) + 3 && now >= enabledAt + minimum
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
    private var printedFace: ModelEntity?

    // Keep the engraved surface resident on the moving model. A SwiftUI
    // attachment can briefly lose its backing texture when visionOS changes
    // resolution mid-flight. Only the changing shadows and input stay live.
    func printFace(_ inputs: FreeBoardInputs, locale: Locale) -> Bool {
        let view = FreeBoardFace(inputs: inputs, geometry: geometry)
            .frame(width: geometry.size.width, height: geometry.faceHeight)
            .environment(\.locale, locale)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        guard let image = renderer.cgImage,
              let texture = try? TextureResource(image: image, options: .init(semantic: .color)) else {
            printedFace?.removeFromParent()
            printedFace = nil
            return false
        }
        var varnish = UnlitMaterial(applyPostProcessToneMap: false)
        varnish.color = .init(tint: .white, texture: .init(texture))
        varnish.opacityThreshold = 0.5
        let face = ModelEntity(mesh: .generatePlane(width: geometry.width, height: geometry.height),
                               materials: [varnish])
        face.position.z = geometry.gridHeight / 2
        printedFace?.removeFromParent()
        placement.content.addChild(face)
        printedFace = face
        return true
    }

    private weak var gridEntity: ViewAttachmentEntity?
    private weak var playEntity: ViewAttachmentEntity?

    func waitForSurface(_ projection: FreePieceProjection, timeout: Duration = .seconds(1.5)) async -> Bool {
        // RealityView can finish loading before its attachments are measured.
        // Wait only for the handoff. Never delay an interrupted space indefinitely.
        let deadline = ContinuousClock.now + timeout
        while !Task.isCancelled, ContinuousClock.now < deadline {
            if let gridEntity, let playEntity, projection.published,
               gridEntity.attachment.bounds.extents.x > 0, playEntity.attachment.bounds.extents.x > 0 {
                attach(gridEntity, height: geometry.gridHeight)
                attach(playEntity, height: geometry.playHeight)
                models?.display(projection.pieces, in: geometry.field, margin: geometry.margin,
                                extraHeight: 2 * geometry.fileBand)
                return true
            }
            try? await Task.sleep(for: .milliseconds(16))
        }
        return false
    }

    var subscriptions = [EventSubscription]()
    let world = Entity()
    // Motion belongs to this intermediate node, never the saved gameplay pose.
    let carrier = Entity()
    private var tracking: (session: ARKitSession, provider: WorldTrackingProvider)?
    private weak var strip: ViewAttachmentEntity?
    private var stripPose: simd_float4x4?
    private var stripSize = SIMD3<Float>.zero
    private var transfer: BoardFlight?
    private var lastStep: CFTimeInterval?
    private var sceneFrame: UInt64 = 0
    static let footDepth: Float = 0.005
    static let windowClearance: Float = 0.004
    let placement: BoardPlacement
    private var origin: Transform?
    private var placementEye: SIMD3<Float>?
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
        var walnut = YashiCraft.finish(UIColor(red: 0.32, green: 0.17, blue: 0.09, alpha: 1),
                                       roughness: 0.46, wood: true)
        if let map = YashiCraft.walnutMap {
            walnut.baseColor = .init(tint: .white, texture: .init(map))
        }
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
        placement.clearanceOffset = { [weak self] pose in
            guard let self, let eye = currentEye ?? placementEye else { return .zero }
            return stripClearance(for: pose, eye: eye)
        }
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

    // Center the board on the bearing of the game window. Looking at a
    // button off-centre must not steer it.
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
        stripPose = nil
        let eye = SIMD3(p.x, p.y, p.z)
        placementEye = eye
        let restored = returning?.restored(for: geometry, origin: start, eye: eye)
        root.transform = restored ?? start
        if let restored { root.position += stripClearance(for: restored, eye: eye) }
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

    // Sample the wearer at placement, reset and return. The board and its
    // controls never follow the viewer.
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
    func windowTransform(_ window: Transform?, eye: SIMD3<Float>?) -> Transform? {
        guard let eye, let window, let origin, root.isEnabled, !placement.holding else { return nil }
        let delta = window.translation - eye
        let direction = origin.rotation.act([0, 1, 0])
        let distance = length(delta)
        guard (0.45...3).contains(distance), dot(direction, delta) > 0.55 * distance,
              dot(root.position - eye, direction) > 0.26,
              (0.45...2.1).contains(root.scale.x) else { return nil }
        let width = window.scale.x
        let normal = window.rotation.act([0,0,1])
        guard (0.12...1.6).contains(width), dot(normal, -delta) > distance * 0.35 else { return nil }
        // Project the window's four corners onto a parallel plane just in
        // front of it. Moving only along the normal would magnify the board
        // and shift off-axis seats. Scale *and* translate about the eye so
        // each point of the live grid stays on its original viewing ray.
        let planeDistance = dot(normal, -delta)
        let widthScale = width / geometry.width
        let backToGrid = geometry.back + Self.footDepth + geometry.gridHeight
        let fraction = (planeDistance - Self.windowClearance) / (planeDistance + widthScale * backToGrid)
        let scaleAtWindow = widthScale * fraction
        let gridCenter = eye + delta * fraction
        let start = Transform(scale: .init(repeating: scaleAtWindow), rotation: window.rotation,
                              translation: gridCenter - normal * (geometry.gridHeight * scaleAtWindow))
        guard clearsViewer(from: start, eye: eye) else { return nil }
        return Transform(matrix: root.transform.matrix.inverse * start.matrix)
    }

    // Once the window retires, its reference may move (e.g. on a remote
    // result). Revalidate the visible carrier, never jump to a new source.
    func stagedPathIsSafe(eye: SIMD3<Float>) -> Bool {
        guard let origin, root.isEnabled, !placement.holding else { return false }
        let start = Transform(matrix: root.transform.matrix * carrier.transform.matrix)
        let direction = origin.rotation.act([0, 1, 0])
        let delta = start.translation - eye
        guard dot(direction, delta) > 0.55 * length(delta),
              dot(root.position - eye, direction) > 0.26,
              (0.45...2.1).contains(root.scale.x) else { return false }
        return clearsViewer(from: start, eye: eye)
    }

    func remainingPathIsSafe(to end: Transform, eye: SIMD3<Float>) -> Bool {
        let base = root.transform.matrix
        let current = Transform(matrix: base * carrier.transform.matrix)
        let target = Transform(matrix: base * end.matrix)
        return clearsViewer(from: current, to: target, eye: eye)
    }

    private func clearsViewer(from start: Transform, to destination: Transform? = nil, eye: SIMD3<Float>) -> Bool {
        let end = destination ?? root.transform
        // Bound the whole rotating board along its path, including pieces.
        // If the viewer moved into the path, switch immediately without motion.
        // The window can be much larger than the tabletop. Interpolate
        // the safety radius along with the scale of the moving board.
        let radius = length(SIMD3(geometry.width / 2 + geometry.rim, geometry.fullHeight / 2,
                                 max(geometry.back + Self.footDepth, geometry.width * 0.15)))
        let center = end.translation - eye
        let path = start.translation - end.translation
        let r = radius * end.scale.max() + 0.10
        let growth = radius * (start.scale.max() - end.scale.max())
        // Squared distance minus squared radius is quadratic. Test both
        // endpoints and any interior minimum throughout the eased motion.
        let a = length_squared(path) - growth * growth
        let b = dot(center, path) - r * growth
        let c = length_squared(center) - r * r
        guard c > 0, a + 2 * b + c > 0 else { return false }
        if a > 0, -b > 0, -b < a, c <= b * b / a { return false }
        return true
    }

    func aligned(with window: Transform?) -> Bool {
        aligned(with: window, eye: currentEye)
    }

    // The window can stay put while the viewer leans. Project the actual
    // face back onto the window plane using the latest tracked eye, including
    // the offset from the carrier origin to the print on the wood.
    func aligned(with window: Transform?, eye: SIMD3<Float>?) -> Bool {
        guard let window, let eye, world.isEnabled, root.isEnabled,
              window.scale.x > 0, !placement.holding else { return false }
        let normal = window.rotation.act([0, 0, 1])
        let depth = dot(normal, eye - window.translation)
        guard depth > 0 else { return false }
        let pose = root.transform.matrix * carrier.transform.matrix
        let halfHeight = geometry.height / (2 * geometry.width)
        for x: Float in [-0.5, 0.5] {
            for y in [-halfHeight, halfHeight] {
                let p = pose * SIMD4(x * geometry.width, y * geometry.width, geometry.gridHeight, 1)
                let ray = SIMD3(p.x, p.y, p.z) - eye
                let forward = -dot(normal, ray)
                guard forward > 0 else { return false }
                let projected = eye + ray * (depth / forward)
                let target = window.translation + window.rotation.act(SIMD3(x, y, 0) * window.scale.x)
                guard distance(projected, target) <= window.scale.x * 0.005 else { return false }
            }
        }
        return true
    }

    // Reproject the staged board using one fresh window/eye pair. Keep
    // the source visible until tracking and rendering have both settled.
    func stage(_ window: Transform?, eye: SIMD3<Float>?) -> Bool {
        guard world.isEnabled, let source = windowTransform(window, eye: eye) else { return false }
        carrier.transform = source
        return aligned(with: window, eye: eye)
    }

    func prepareWindowEntry(_ entry: FreeBoardEntry, restoring: Bool, window: () -> Transform?) async -> Bool {
        // A reduced-motion cut needs a safe endpoint before staging. For a
        // regular flight, preserve the zoom unless we actually need a cut.
        if entry == .stationary, restoring { validateStationaryRestore() }
        guard entry == .animated || window() != nil else { return false }
        let ready = await prepareLift(window: window, stationary: entry == .stationary)
        if !ready, entry == .animated, restoring, !carrier.isEnabled, !Task.isCancelled {
            validateStationaryRestore()
        }
        return ready
    }

    /// Allow the system reveal to settle. Never accumulate failures against
    /// one frozen eye pose. Only retire the source after a safe current sample.
    private func prepareLift(window: () -> Transform?, stationary: Bool) async -> Bool {
        #if DEBUG && targetEnvironment(simulator)
        // Exercise a rejected flight without moving the shared simulator's camera.
        if BoardAccess.isolatedHostFixture, ProcessInfo.processInfo.arguments.contains("--blocked-lift") {
            return false
        }
        #endif
        let deadline = ContinuousClock.now + .milliseconds(800)
        var firstFrame: UInt64?
        var reveal: BoardReveal?
        let warmSculptures = geometry.title == .chess
        var opaqueSince: UInt64?
        defer {
            if warmSculptures { carrier.components.remove(OpacityComponent.self) }
        }
        var lastSample: ContinuousClock.Instant?
        var previousWindow: Transform?
        while !Task.isCancelled, ContinuousClock.now < deadline {
            let eye = currentEye
            let target = window()
            if root.scene != nil, stage(target, eye: eye) {
                lastSample = .now
                previousWindow = target
                if firstFrame == nil { firstFrame = sceneFrame }
                if let reveal {
                    if warmSculptures, opaqueSince == nil {
                        if reveal.modelsReady(frame: sceneFrame, now: .now) {
                            carrier.components.remove(OpacityComponent.self)
                            opaqueSince = sceneFrame
                        }
                    } else if reveal.ready(frame: sceneFrame, now: .now, opaqueSince: opaqueSince,
                                           stationary: stationary) {
                        return true
                    }
                } else if let firstFrame, sceneFrame >= firstFrame + 3 {
                    if warmSculptures {
                        // Keep the render pass active without exposing its first composite.
                        carrier.components.set(OpacityComponent(opacity: 0.001))
                        opaqueSince = nil
                    }
                    carrier.isEnabled = true
                    reveal = BoardReveal(firstFrame: sceneFrame, enabledAt: .now)
                }
            } else if eye == nil, let target, let lastSample, world.isEnabled,
                      root.scene != nil, reveal != nil, lastSample + .milliseconds(48) > .now,
                      let previousWindow, FreeBoardSpace.registered(previousWindow, with: target) {
                // One dropped tracking sample must not flicker a stationary
                // model. Never retire the source or advance from stale data.
            } else {
                if reveal != nil {
                    carrier.isEnabled = false
                    reveal = nil
                }
                // A stationary switch needs no swept path. With a valid
                // eye sample, use the safe endpoint instead of retrying.
                if stationary, eye != nil { return false }
                firstFrame = nil
            }
            try? await Task.sleep(for: .milliseconds(12))
        }
        return false
    }

    // Give SwiftUI time to mount the destination or retire the source.
    // An inactive scene must never block returning to a usable window.
    @discardableResult
    func waitForFrames(_ count: UInt64, timeout: Duration = .milliseconds(160)) async -> Bool {
        let goal = sceneFrame + count
        let deadline = ContinuousClock.now + timeout
        while !Task.isCancelled, sceneFrame < goal, root.scene != nil, ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(8))
        }
        return !Task.isCancelled && root.scene != nil && sceneFrame >= goal
    }

    /// After hiding the source there is no longer an overlapping pair to
    /// align. Recheck the *whole* swept path before each direction instead.
    func fly(toWindow: Bool, window: () -> Transform?) async -> Transform? {
        let limit = ContinuousClock.now + .milliseconds(160)
        while !Task.isCancelled, ContinuousClock.now < limit {
            if root.scene != nil, world.isEnabled, let target = window(), let eye = currentEye,
               let end = toWindow ? windowTransform(target, eye: eye) : (stagedPathIsSafe(eye: eye) ? Transform() : nil) {
                if toWindow { placement.cancel() }
                let start = carrier.transform
                let near = root.transform.matrix
                let a = near * SIMD4(start.translation, 1)
                let b = near * SIMD4(end.translation, 1)
                let viewer = SIMD4(eye, 1)
                transfer = BoardFlight(start: start, end: end, distanceRatio: distance(a, viewer) / distance(b, viewer))
                lastStep = nil
                await waitForTransfer()
                guard transfer?.complete == true, !Task.isCancelled else { return nil }
                #if DEBUG && targetEnvironment(simulator)
                if BoardAccess.isolatedHostFixture, let run = ProcessInfo.processInfo.environment["BOARD_HOST_TEST"] {
                    let direction = toWindow ? "landed" : "lifted"
                    let name = CFNotificationName(rawValue: "media.jenny.BoardGames.\(direction).\(run)" as CFString)
                    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), name, nil, nil, true)
                }
                #endif
                return target
            }
            try? await Task.sleep(for: .milliseconds(12))
        }
        return nil
    }

    // The strip can push a large restored board just beyond the allowed
    // reach. Correct that once, while hidden, using the original eye sample.
    // Subsequent movement or tracking loss still cancels an unsafe reveal.
    func validateStationaryRestore() {
        guard let origin, let placementEye, let savedPose,
              savedPose.restored(for: geometry, origin: origin, eye: placementEye) == nil else { return }
        root.transform = origin
    }

    var canRevealInPlace: Bool {
        guard root.scene != nil, world.isEnabled, let origin, let eye = currentEye else { return false }
        return savedPose?.restored(for: geometry, origin: origin, eye: eye) != nil
    }

    // The stationary board and window can be far apart. Warm the hidden
    // destination, then swap them without a fade or a suspension in between.
    func revealInPlace(whenReady: () async -> Bool, retireWindow: () -> Void) async -> Bool {
        // Removing OpacityComponent can leave the opaque mesh one frame
        // behind the labels. Keep the mesh opaque and warm it below pixel
        // size for any stationary fallback. The saved root pose is untouched.
        carrier.transform = Transform(scale: .init(repeating: 0.0002))
        carrier.isEnabled = true
        let ready = await whenReady() && !Task.isCancelled
        if !ready { carrier.isEnabled = false }
        carrier.transform = Transform()
        guard ready else { return false }
        retireWindow()
        return true
    }

    func waitForStationaryBoard() async -> Bool {
        let reveal = BoardReveal(firstFrame: sceneFrame, enabledAt: .now)
        while !reveal.ready(frame: sceneFrame, now: .now, stationary: true) {
            guard await waitForFrames(1), canRevealInPlace else { return false }
        }
        return true
    }

    func sceneDidUpdate() {
        sceneFrame &+= 1
        guard var flight = transfer else {
            if carrier.isEnabled { updateStrip() }
            return
        }
        guard !flight.complete, world.isEnabled else { return }
        let now = CACurrentMediaTime()
        defer { lastStep = now }
        // Brief tracking gaps pause progress. A wearer leaning into the
        // remaining swept volume ends the flight back in the live window.
        guard let previous = lastStep, let eye = currentEye else { return }
        guard remainingPathIsSafe(to: flight.end, eye: eye) else {
            transfer = nil
            carrier.isEnabled = false
            return
        }
        carrier.transform = flight.advance(by: now - previous)
        transfer = flight
    }

    private func waitForTransfer() async {
        let limit = ContinuousClock.now + .seconds(2.5)
        var stall = ContinuousClock.now + .milliseconds(450)
        var last = sceneFrame
        while !Task.isCancelled, transfer?.complete == false, root.scene != nil, world.isEnabled,
              ContinuousClock.now < limit {
            if sceneFrame != last {
                last = sceneFrame
                stall = ContinuousClock.now + .milliseconds(450)
            } else if ContinuousClock.now >= stall {
                break
            }
            try? await Task.sleep(for: .milliseconds(10))
        }
    }

    func finishTransfer() {
        transfer = nil
        carrier.transform = Transform()
        carrier.isEnabled = true
    }


    /// Local to placement.content. The top edge of the glass stays just
    /// outside the near rim, including the number bands. As the board lies
    /// down, a shallow hinge raises that edge, never dipping below the wood.
    func stripTransform(board: Transform, size: SIMD3<Float>) -> Transform? {
        let zoom = board.scale.x
        guard zoom.isFinite, zoom > 0, size.x > 0, size.y > 0 else { return nil }
        let level = simd_clamp(board.rotation.act([0,0,1]).y, 0, 1)
        // Match the board one-for-one through normal manipulation. At the
        // extremes preserve readable buttons without growing past the rim.
        let zoomFactor = simd_clamp(zoom, 0.75, 1.30) / zoom
        let scale = min(1.12, 0.48 / size.x) * zoomFactor
        // A tall decision panel must not rise in front of the near rank.
        // Limit its lift while keeping the lower edge above the playing plane.
        let height = size.y * scale
        let angle = min(level * level * .pi / 6, asin(min(1, 0.045 / height)))
        let hinge = simd_quatf(angle: angle, axis: [1,0,0])
        let half = hinge.act([0, height * 0.5, 0])
        let gap = 0.012 + 0.025 * level * level
        return Transform(scale: .init(repeating: scale), rotation: hinge,
                         translation: [0, -geometry.fullHeight / 2 - gap - half.y, 0.004 + half.z])
    }

    // Leave the entire strip in front of the seat, including when the board
    // is rolled. Reserve space for Info before RealityKit measures it. Move
    // only on placement or a gesture, never in response to a head movement.
    func stripClearance(for board: Transform, eye: SIMD3<Float>) -> SIMD3<Float> {
        var direction = board.translation - eye
        direction.y = 0
        guard length_squared(direction) > 0.0001 else { return .zero }
        direction = normalize(direction)
        // At full zoom allow for the 800-point details stack including
        // deployment or scoring. Ramp up the reserve to keep the initial
        // tabletop still when the player first takes hold of an edge.
        let zoom = simd_clamp(board.scale.x - 1, 0, 1)
        let reserve = SIMD3<Float>(0.8, 0.35 + 0.19 * zoom, 0)
        let clearance = min(0.10, 0.05 * board.scale.x)
        var offset: Float = 0
        for size in [reserve, stripSize] {
            guard let strip = stripTransform(board: board, size: size) else { continue }
            let transform = board.matrix * strip.matrix
            // Project the two half-axes to find the closest glass corner.
            let axis = SIMD4<Float>(direction, 0)
            let depth = dot(axis, transform.columns.3 - SIMD4(eye, 1))
            let extent = abs(dot(axis, transform.columns.0)) * size.x / 2
                + abs(dot(axis, transform.columns.1)) * size.y / 2
            offset = max(offset, clearance + extent - depth)
        }
        return direction * offset
    }

    func installStrip(_ attachment: ViewAttachmentEntity) {
        if strip !== attachment {
            strip?.removeFromParent()
            strip = attachment
            stripPose = nil
            placement.content.addChild(attachment)
        }
        updateStrip()
    }

    func updateStrip() {
        guard let strip, root.isEnabled, transfer == nil else { return }
        let pose = placement.content.transformMatrix(relativeTo: world)
        let size = strip.attachment.bounds.extents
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
        if height == geometry.gridHeight { gridEntity = entity }
        else { playEntity = entity }
        if entity.parent !== placement.content { placement.content.addChild(entity) }
        let width = entity.attachment.bounds.extents.x
        let span = height == geometry.gridHeight ? geometry.gridWidth : geometry.width
        if width > 0 { entity.scale = .init(repeating: span / width) }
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
    // Keep the fallback opt-in. RealityView can snapshot an attachment
    // before the initial print attempt and retain it until the next tick.
    @State private var useLiveFace = false
    @State private var moving = false
    @AppStorage(BoardDisplay.key + ".movementHintSeen") private var hintSeen = false
    @State private var hintVisible = false
    @State private var ready = false
    @State private var placed = false
    @State private var entering = false
    @Environment(\.scenePhase) private var phase

    var body: some View {
        let geometry = rig.geometry
        let size = geometry.size
        let pieces = projection.pieces
        let visible = !space.covered && phase == .active && space.board != nil && !space.suppressTabletop
        let transferring = !placed || entering || space.returning
        let canHint = placed && visible && space.opened && !space.detailsVisible && !frame.inputs.hasSelection && !moving
        RealityView { content, attachments in
            // Establish the hierarchy before the asynchronous model load. The
            // system can already be measuring the SwiftUI attachments then.
            content.add(rig.world)
            content.add(YashiCraft.windowLight())
            if let grid = attachments.entity(for: "grid") { rig.attach(grid, height: geometry.gridHeight) }
            if let play = attachments.entity(for: "play") { rig.attach(play, height: geometry.playHeight) }
            if let strip = attachments.entity(for: "strip") { rig.installStrip(strip) }
            let models = await YashiModelLayer.atelierLayer(
                goban: geometry.title == .go,
                marblePlane: geometry.title == .star ? geometry.playHeight / geometry.unit : nil
            )
            models.scale = .init(repeating: geometry.unit)
            rig.models = models
            rig.placement.content.addChild(models)
            rig.subscriptions = [
                content.subscribe(to: SceneEvents.Update.self) { [weak currentRig = rig] _ in
                    currentRig?.sceneDidUpdate()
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
            ready = true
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
            // Keep the same three attachment identities across the handoff.
            // Disable input until placement without rearranging the grid,
            // playing surface or controls while visionOS mounts the scene.
            Attachment(id: "strip") {
                FreeBoardStrip(owner: owner, frame: frame, hintVisible: hintVisible)
                    .environment(space)
                    .environment(\.freeBoardOwner, owner)
                    .environment(\.locale, space.locale)
                    .opacity(transferring ? 0 : 1)
                    .allowsHitTesting(visible && !moving && !transferring)
                    .accessibilityHidden(!visible || transferring)
            }
            Attachment(id: "grid") {
                Color.clear
                    .frame(width: size.width, height: geometry.faceHeight)
                    .background {
                        // SwiftUI and RealityKit can finish revealing a frame
                        // apart. Keep the matching print on the shadow layer
                        // until the physical set has taken over completely.
                        // Chess has an engraved model and complete sculptures.
                        // An opaque second field in the attachment can appear a
                        // frame before the models and cover every piece.
                        if useLiveFace || (geometry.title != .chess && !placed && space.enteringFromWindow) {
                            FreeBoardFace(inputs: frame.inputs, geometry: geometry)
                                .background {
                                    if !placed && space.enteringFromWindow {
                                        BoardRim(corner: geometry.railPoints * 0.16, rail: geometry.railPoints)
                                    }
                                }
                        }
                    }
                    .overlay {
                        // The window already owns the flat chess profiles. A second
                        // copy in this attachment could flash over the sculptures.
                        YashiContactShadows(pieces: pieces)
                            .frame(width: geometry.field.width, height: geometry.field.height)
                    }
                    .padding(geometry.railPoints)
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
        .onChange(of: FreeFacePattern(frame.inputs, locale: space.locale), initial: true) {
            useLiveFace = !rig.printFace(frame.inputs, locale: space.locale)
        }
        .task(id: ready && space.opened ? space.reset : nil) {
            guard ready, space.opened else { return }
            let request = space.reset
            rig.placement.cancel()
            #if DEBUG && targetEnvironment(simulator)
            if BoardAccess.isolatedHostFixture, ProcessInfo.processInfo.environment["YASHI_SCENE"] == "xiangqiHeld" {
                moving = true
            }
            #endif
            let entry = FreeBoardEntry(placed: placed, fromWindow: space.enteringFromWindow,
                                       reduceMotion: FreeBoardEntry.reducedMotion(reduceMotion))
            if entry != .direct {
                let measured = await rig.waitForSurface(projection)
                guard !Task.isCancelled, owner == space.owner, request == space.reset else { return }
                guard measured else {
                    // Leave the current turn visible and allow an immediate retry.
                    space.requestWindow(owner)
                    return
                }
            }
            rig.carrier.isEnabled = entry == .direct
            await rig.placeWhenReady(controls: { space.windowCenter }, returning: space.returningPose) {
                await rig.trackedHead()
            }
            guard !Task.isCancelled, owner == space.owner, request == space.reset else { return }
            if rig.root.isEnabled {
                if entry != .direct {
                    entering = true
                    defer { entering = false }
                    let current = {
                        owner == space.owner && request == space.reset && !space.covered &&
                        space.opened && space.board != nil
                    }
                    let window: () -> Transform? = { current() ? space.windowPose : nil }
                    // A stationary handoff doesn't need a path to the window.
                    let canPlace = {
                        current() && (entry == .stationary || space.windowPose != nil) && rig.canRevealInPlace
                    }
                    // Even without motion, prepare the set over its matching
                    // window so the wood and print are visible together.
                    let ready = await rig.prepareWindowEntry(entry, restoring: space.returningPose != nil, window: window)
                    guard !Task.isCancelled, owner == space.owner, request == space.reset else { return }
                    let cut = ready && entry == .stationary && canPlace() && rig.aligned(with: window())
                    var finished = false
                    if cut {
                        // Cut to the saved pose in finishTransfer below. No
                        // suspension or interpolation after releasing the window.
                        space.lifted(owner, request: request)
                        finished = true
                    } else if ready, entry == .animated {
                        space.lifted(owner, request: request)
                        await rig.waitForFrames(3)
                        finished = await rig.fly(toWindow: false, window: window) != nil
                    } else if (entry == .stationary || !rig.carrier.isEnabled), canPlace() {
                        // A late tracking sample may have enabled the source
                        // just before the staging deadline. A stationary cut
                        // can safely restart hidden at the destination.
                        finished = await rig.revealInPlace {
                            guard await rig.waitForStationaryBoard() else { return false }
                            return canPlace()
                        } retireWindow: {
                            space.lifted(owner, request: request)
                        }
                        // Keep the live print mounted while the full-size
                        // set takes over, just as in the animated handoff.
                        if finished { await rig.waitForFrames(3) }
                    }
                    guard !Task.isCancelled, owner == space.owner, request == space.reset else { return }
                    if !finished {
                        // Tracking or rendering stopped. Return to the same
                        // match, never expose the nearby endpoint on timeout.
                        rig.carrier.isEnabled = false
                        space.requestWindow(owner)
                        return
                    }
                    rig.finishTransfer()
                    if cut {
                        // Keep the backup print across the abrupt change in
                        // projection while the model settles at tabletop size.
                        await rig.waitForFrames(3)
                        guard !Task.isCancelled, owner == space.owner, request == space.reset else { return }
                    }
                }
                placed = true
                space.didPosition(owner, request: request, rig: rig)
                #if DEBUG && targetEnvironment(simulator)
                // Let UI tests wait for the scene handoff before taking the
                // first accessibility snapshot of the immersive space.
                if BoardAccess.isolatedHostFixture, let run = ProcessInfo.processInfo.environment["BOARD_HOST_TEST"] {
                    let name = CFNotificationName(rawValue: "media.jenny.BoardGames.placed.\(run)" as CFString)
                    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), name, nil, nil, true)
                }
                #endif
                await rig.maintainTracking()
            } else {
                // Without a reliable origin, offer a retry in the match window.
                space.leave(owner, interrupted: true) { await dismiss() }
            }
        }
        // Attachment subtrees can remount as RealityKit measures their size.
        // Keep the first-use timer on the scene so it survives remeasurement.
        .task(id: canHint) {
            hintVisible = false
            guard canHint, !hintSeen else { return }
            hintSeen = true
            hintVisible = true
            do { try await Task.sleep(for: .seconds(9)) } catch { return }
            hintVisible = false
        }
        .onChange(of: space.alignment) { _, request in
            hintVisible = false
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
            // Never reset a departing board to its near pose in view.
            rig.world.isEnabled = false
            rig.finishTransfer()
            rig.placement.cancel()
        }
    }
}

/// The board surface and empty targets share the playing plane. Only
/// inscriptions and piece-specific feedback rise above the wood.
// An immutable description of the printed field. Never include ranks,
// stone positions, turn indicators or transient gestures in the texture.
struct FreeFacePattern: Equatable {
    let title: BoardTitle
    let flipped: Bool
    let focus: YashiFocus
    let rotation: Int
    let configuration: Int
    let locale: Locale

    init(_ inputs: FreeBoardInputs, locale: Locale) {
        self.locale = locale
        title = inputs.position.title
        flipped = inputs.flipped
        focus = inputs.focus
        switch inputs.position {
        case .star(let match):
            rotation = inputs.orientation
            configuration = match.board.seatCount
        case .junqi(let view):
            rotation = view.board.displayRotation(viewer: view.viewer, flipped: inputs.flipped)
            configuration = view.board.columns
        case .go(let match):
            rotation = 0
            configuration = match.board.size.rawValue
        default:
            rotation = 0
            configuration = 0
        }
    }
}

private struct FreeBoardFace: View {
    let inputs: FreeBoardInputs
    let geometry: FreeBoardGeometry

    var body: some View {
        let size = geometry.size
        switch inputs.position {
        case .xiangqi:
            XiangqiSurface(step: size.width / XiangqiFace.files, flipped: inputs.flipped, spatial: true)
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
