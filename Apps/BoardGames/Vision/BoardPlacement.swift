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
    enum Kind { case table, floor, wall }
    let kind: Kind
    let extent: Transform
    let width, height: Float

    init(kind: Kind, extent: Transform, width: Float, height: Float) {
        self.kind = kind
        self.extent = extent
        self.width = width
        self.height = height
    }

    init?(_ anchor: PlaneAnchor) {
        let kind: Kind
        switch (anchor.alignment, anchor.surfaceClassification) {
        case (.horizontal, .table): kind = .table
        case (.horizontal, .floor): kind = .floor
        case (.vertical, .wall): kind = .wall
        default: return nil
        }
        let bounds = anchor.geometry.extent
        self.init(kind: kind, extent: Transform(matrix: anchor.originFromAnchorTransform * bounds.anchorFromExtentTransform),
                  width: bounds.width, height: bounds.height)
    }

    func target(for board: Transform, footprint: BoardFootprint, retaining: Bool = false) -> Transform? {
        let normal = extent.rotation.act([0,1,0])
        let front = board.rotation.act([0,0,1])
        // Once acquired, keep the preview through small hand tremors.
        let angle: Float = retaining ? 19 : 15
        guard simd_dot(normal, front) >= cos(angle * .pi / 180) else { return nil }
        let delta = board.translation - extent.translation
        let distance = simd_dot(delta, normal) - footprint.footDepth * board.scale.z
        guard abs(distance) <= (retaining ? 0.065 : 0.05) else { return nil }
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
    private weak var heldBoard: Entity?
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
        let tint = UnlitMaterial(color: .init(red: 1, green: 0.84, blue: 0.5, alpha: 1))
        let w = footprint.width + 0.024, h = footprint.height + 0.024
        let line: Float = 0.003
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
        settling?.stop()
        settling = nil
        released = false
        heldBoard = nil
        candidate = nil
        preview.isEnabled = false
    }

    func begin(_ board: Entity) {
        cancel()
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
        guard accept, let landing, let surface = surfaces[landing.id], surface.kind == landing.kind,
              simd_distance(board.position, landing.pose.translation) <= 0.025,
              abs(simd_dot(board.orientation.vector, landing.pose.rotation.vector)) >= cos(Float.pi / 36),
              simd_distance(board.scale, landing.pose.scale) < 0.05,
              let target = surface.target(for: landing.target, footprint: footprint),
              simd_distance(target.translation, landing.target.translation) <= 0.02 else { return }
        if animated, board.scene != nil {
            settling = board.move(to: target, relativeTo: board.parent, duration: 0.14, timingFunction: .easeOut)
        } else {
            board.transform = target
        }
    }

    func setSurface(_ surface: BoardSurface?, id: UUID) {
        surfaces[id] = surface
        if candidate?.id == id, surface?.kind != candidate?.kind {
            candidate = nil
            preview.isEnabled = false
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
        candidate = nil
        preview.isEnabled = false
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
