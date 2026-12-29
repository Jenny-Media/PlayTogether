import ARKit
import RealityKit
import SwiftUI

/// Physical dimensions in metres. The front of a free board is local +Z.
struct BoardFootprint {
    let width, height, footDepth: Float
}

/// A detected extent is centred on its own XZ plane. The ARKit anchor may
/// have a different origin and orientation, especially after refinement.
struct BoardSurface {
    enum Kind {
        case table, floor, wall, level

        // ARKit may identify the same horizontal extent as a table or
        // floor in the brief interval between release and settling.
        func matches(_ other: Kind) -> Bool {
            self == other || (self != .wall && other != .wall && (self == .level || other == .level))
        }
    }
    let kind: Kind
    let extent: Transform
    let width, height: Float

    init(kind: Kind, extent: Transform, width: Float, height: Float) {
        self.kind = kind
        self.extent = extent
        self.width = width
        self.height = height
    }

    // Classification can lag geometry. Accept a level or upright plane
    // while it is unlabelled, but never override a known door, window, etc.
    static func kind(alignment: PlaneAnchor.Alignment, classification: SurfaceClassification) -> Kind? {
        switch (alignment, classification) {
        case (.horizontal, .table): .table
        case (.horizontal, .floor): .floor
        case (.horizontal, .none): .level
        case (.vertical, .wall), (.vertical, .none): .wall
        default: nil
        }
    }

    init?(_ anchor: PlaneAnchor) {
        guard let kind = Self.kind(alignment: anchor.alignment, classification: anchor.surfaceClassification)
        else { return nil }
        let bounds = anchor.geometry.extent
        self.init(kind: kind, extent: Transform(matrix: anchor.originFromAnchorTransform * bounds.anchorFromExtentTransform),
                  width: bounds.width, height: bounds.height)
    }

    func target(for board: Transform, footprint: BoardFootprint, retaining: Bool = false) -> Transform? {
        let delta = board.translation - extent.translation
        let front = board.rotation.act([0,0,1])
        var normal = extent.rotation.act([0,1,0])
        // Either side of a partition can face the room. Reverse the normal
        // only when both the centre and the playing face are on that side.
        if kind == .wall, simd_dot(delta, normal) < 0, simd_dot(front, normal) < 0 {
            normal = -normal
        }
        // Measure the back of the board, not a hand or the nearest
        // tilted corner. Allow a little overshoot, but don't reach through
        // a wall or mount to the underside of a horizontal plane.
        guard kind == .wall ? abs(normal.y) < 0.2 : normal.y > 0.98 else { return nil }
        let angle: Float = retaining ? 48 : 40
        guard simd_dot(normal, front) >= cos(angle * .pi / 180) else { return nil }
        let distance = simd_dot(delta, normal) - footprint.footDepth * board.scale.z
        guard distance >= (retaining ? -0.10 : -0.07),
              distance <= (retaining ? 0.23 : 0.18) else { return nil }
        let rotation: simd_quatf
        if kind == .wall {
            // Mount upright even if the wearer held the board diagonally.
            let right = normalize(cross(SIMD3<Float>(0,1,0), normal))
            rotation = simd_quatf(simd_float3x3(columns: (right, cross(normal, right), normal)))
        } else {
            // Flatten the board without changing which side faces the player.
            rotation = simd_quatf(from: front, to: normal) * board.rotation
        }
        // Project the scaled, rotated footprint including the rails onto
        // both axes. A nearby centre alone can leave two feet off the edge.
        let local = extent.rotation.inverse
        let center = abs(local.act(delta))
        let halfX = abs(local.act(rotation.act([1,0,0]))) * (footprint.width * board.scale.x / 2)
        let halfY = abs(local.act(rotation.act([0,1,0]))) * (footprint.height * board.scale.y / 2)
        let bounds = center + halfX + halfY
        guard bounds.x <= width / 2, bounds.z <= height / 2 else { return nil }
        return Transform(scale: board.scale, rotation: rotation, translation: board.translation - normal * distance)
    }
}

@MainActor final class BoardPlacement {
    static let key = "vision.autoSnap"
    let preview = Entity()
    // This indicator is on the held rim, always visible even if the
    // board itself occludes the target projected onto the surface.
    let ready = Entity()
    let footprint: BoardFootprint
    private var surfaces = [UUID: BoardSurface]()
    private var observing: UUID?
    private struct Landing {
        let id: UUID
        let kind: BoardSurface.Kind
        let pose: Transform
        let target: Transform
    }
    private var candidate: Landing?
    private var settling: AnimationPlaybackController?
    private var released = false
    private var confirmation: Task<Void, Never>?
    private weak var heldBoard: Entity?
    private weak var feedback: FreeBoardSpace?
    var holding: Bool { heldBoard != nil }
    private var provider: PlaneDetectionProvider?
    private var session: ARKitSession?

    private var tracking: Bool {
        if let provider { return provider.state == .running }
        return !surfaces.isEmpty
    }

    init(footprint: BoardFootprint, surfaces: [UUID: BoardSurface] = [:]) {
        self.surfaces = surfaces
        self.footprint = footprint
        preview.isEnabled = false
        ready.isEnabled = false
        let tint = UnlitMaterial(color: .init(red: 0.36, green: 1, blue: 0.82, alpha: 1))
        let w = footprint.width + 0.058, h = footprint.height + 0.058
        let line: Float = 0.006
        var wash = tint
        wash.blending = .transparent(opacity: 0.22)
        let silhouette = ModelEntity(mesh: .generatePlane(width: w, height: h, cornerRadius: 0.012), materials: [wash])
        silhouette.position.z = 0.004 - footprint.footDepth
        preview.addChild(silhouette)
        // Bright corner caps complement the gold grab lines without
        // covering any of the edge cells or becoming gesture targets.
        for x: Float in [-1, 1] {
            for y: Float in [-1, 1] {
                for horizontal in [true, false] {
                    let size: SIMD3<Float> = horizontal ? [0.068,0.009,0.003] : [0.009,0.068,0.003]
                    let cap = ModelEntity(mesh: .generateBox(size: size, cornerRadius: 0.0015), materials: [tint])
                    cap.position = [x * (footprint.width - size.x - 0.006) / 2,
                                    y * (footprint.height - size.y - 0.006) / 2, 0.003]
                    ready.addChild(cap)
                }
            }
        }
        for side: Float in [-1, 1] {
            for horizontal in [true, false] {
                let size: SIMD3<Float> = horizontal ? [w,line,line] : [line,h,line]
                let edge = ModelEntity(mesh: .generateBox(size: size, cornerRadius: line/2), materials: [tint])
                edge.position = [horizontal ? 0 : side*w/2, horizontal ? side*h/2 : 0, 0.003-footprint.footDepth]
                preview.addChild(edge)
            }
        }
    }

    func cancel() {
        confirmation?.cancel()
        confirmation = nil
        settling?.stop()
        settling = nil
        released = false
        feedback?.snapHint = nil
        feedback = nil
        heldBoard = nil
        candidate = nil
        preview.isEnabled = false
        ready.isEnabled = false
    }

    func begin(_ board: Entity, reportingTo space: FreeBoardSpace? = nil) {
        cancel()
        feedback = space
        heldBoard = board
        update(board)
    }

    func update(_ board: Entity) {
        guard heldBoard === board, !released else { return }
        let pose = board.transform
        let previous = candidate?.id
        var nearest: Float = .infinity
        candidate = nil
        if tracking {
            for (id, surface) in surfaces {
                guard let target = surface.target(for: pose, footprint: footprint,
                                                  retaining: id == previous) else { continue }
                let distance = simd_distance_squared(pose.translation, target.translation)
                if distance < nearest {
                    nearest = distance
                    candidate = Landing(id: id, kind: surface.kind, pose: pose, target: target)
                    preview.transform = target
                }
            }
        }
        preview.isEnabled = candidate != nil
        ready.isEnabled = candidate != nil
        let hint: FreeBoardSpace.SnapHint = candidate != nil ? .ready : (tracking && !surfaces.isEmpty ? .align : .search)
        if feedback?.snapHint != hint { feedback?.snapHint = hint }
    }

    func release(cancelled: Bool) {
        if cancelled { cancel() }
        else { released = true }
    }

    func end(_ board: Entity, animated: Bool = false) {
        // RealityKit may refine the final transform after WillRelease. Honor
        // the visible landing, never a new plane discovered after letting go.
        let landing = candidate
        let accept = heldBoard === board && released && tracking
        cancel()
        guard accept, let landing, let surface = surfaces[landing.id], surface.kind.matches(landing.kind),
              simd_distance(board.position, landing.pose.translation) <= 0.06,
              abs(simd_dot(board.orientation.vector, landing.pose.rotation.vector)) >= cos(Float.pi / 18),
              simd_distance(board.scale, landing.pose.scale) < 0.08,
              let target = surface.target(for: landing.target, footprint: footprint),
              simd_distance(target.translation, landing.target.translation) <= 0.04 else { return }
        if animated, board.scene != nil {
            settling = board.move(to: target, relativeTo: board.parent, duration: 0.18, timingFunction: .easeOut)
            ready.isEnabled = true
            confirmation = Task { [weak self] in
                do { try await Task.sleep(for: .milliseconds(400)) } catch { return }
                self?.ready.isEnabled = false
            }
        } else {
            board.transform = target
        }
    }

    func setSurface(_ surface: BoardSurface?, id: UUID) {
        surfaces[id] = surface
        if let landing = candidate, landing.id == id, surface?.kind.matches(landing.kind) != true {
            candidate = nil
            preview.isEnabled = false
            ready.isEnabled = false
        }
        if let heldBoard { update(heldBoard) }
    }

    func stop() {
        cancel()
        observing = nil
        clearTracking()
    }

    private func clearTracking() {
        session?.stop()
        session = nil
        provider = nil
        surfaces.removeAll()
        feedback?.snapHint = .search
        candidate = nil
        preview.isEnabled = false
        ready.isEnabled = false
    }

    // Both startup failures and interrupted streams need a fresh provider.
    // A stale task must never stop the next board's session or prompt again.
    func monitor(attempt: (Bool) async -> Bool,
                 wait: (Int) async throws -> Void = { try await Task.sleep(for: .seconds($0)) }) async {
        guard !Task.isCancelled else { return }
        stop()
        let token = UUID()
        observing = token
        defer { if token == observing { stop() } }
        var delay = 1
        while !Task.isCancelled, observing == token {
            let retry = await attempt(delay == 1)
            guard !Task.isCancelled, observing == token, retry else { return }
            clearTracking()
            do { try await wait(delay) } catch { return }
            delay = min(15, delay * 2)
        }
    }

    func observe(space: FreeBoardSpace) async {
        #if !targetEnvironment(simulator)
        guard PlaneDetectionProvider.isSupported else { return }
        await monitor { prompt in
            let session = ARKitSession()
            self.session = session
            let authorization = prompt
                ? await session.requestAuthorization(for: [.worldSensing])
                : await session.queryAuthorization(for: [.worldSensing])
            guard !Task.isCancelled, self.session === session else { return false }
            space.sensingDenied = authorization[.worldSensing] == .denied
            guard authorization[.worldSensing] == .allowed else { return false }
            let planes = PlaneDetectionProvider(alignments: [.horizontal, .vertical])
            do { try await session.run([planes]) }
            catch { return true }
            guard !Task.isCancelled, self.session === session else { return false }
            provider = planes
            // The room may already be mapped when this game opens.
            for anchor in planes.allAnchors {
                setSurface(BoardSurface(anchor), id: anchor.id)
            }
            await withTaskGroup(of: Void.self) { group in
                group.addTask {
                    for await update in planes.anchorUpdates {
                        guard !Task.isCancelled else { return }
                        await self.receive(update, from: planes)
                    }
                }
                group.addTask {
                    for await event in session.events {
                        if Task.isCancelled || planes.state == .stopped { return }
                        if case .dataProviderStateChanged(_, .stopped, _) = event { return }
                    }
                }
                await group.next()
                group.cancelAll()
                session.stop()
            }
            return true
        }
        #endif
    }

    private func receive(_ update: AnchorUpdate<PlaneAnchor>, from planes: PlaneDetectionProvider) {
        guard provider === planes else { return }
        setSurface(update.event == .removed ? nil : BoardSurface(update.anchor), id: update.anchor.id)
    }
}
