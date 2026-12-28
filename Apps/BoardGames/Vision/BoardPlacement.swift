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

    func target(for board: Transform, footprint: BoardFootprint) -> Transform? {
        let normal = extent.rotation.act([0,1,0])
        let front = board.rotation.act([0,0,1])
        guard simd_dot(normal, front) >= cos(Float.pi / 12) else { return nil }
        let delta = board.translation - extent.translation
        let distance = simd_dot(delta, normal) - footprint.footDepth * board.scale.z
        guard abs(distance) <= 0.05 else { return nil }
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
    private var candidate: UUID?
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
        var nearest: Float = .infinity
        candidate = nil
        if tracking {
            for (id, surface) in surfaces {
                guard let target = surface.target(for: pose, footprint: footprint) else { continue }
                let distance = simd_distance_squared(pose.translation, target.translation)
                if distance < nearest {
                    nearest = distance
                    candidate = id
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

    func end(_ board: Entity) {
        defer { cancel() }
        // Only accept the last previewed surface. A tracking change, cancelled
        // gesture, a lock, or a release in midair leaves the pose alone.
        guard heldBoard === board, released, tracking, let candidate,
              let target = surfaces[candidate]?.target(for: board.transform, footprint: footprint) else { return }
        board.transform = target
    }

    func stop() {
        cancel()
        observing = nil
        session?.stop()
        session = nil
        provider = nil
        surfaces.removeAll()
    }

    func observe(space: FreeBoardSpace) async {
        #if !targetEnvironment(simulator)
        guard PlaneDetectionProvider.isSupported else { return }
        stop()
        let token = UUID()
        observing = token
        defer { if token == observing { stop() } }
        // A resolved head anchor can precede plane tracking. Retry a failed
        // provider with a fresh session, without repeating a permission prompt.
        var delay = 1
        while !Task.isCancelled, observing == token {
            let session = ARKitSession()
            self.session = session
            let authorization = delay == 1
                ? await session.requestAuthorization(for: [.worldSensing])
                : await session.queryAuthorization(for: [.worldSensing])
            guard !Task.isCancelled, observing == token else { return }
            space.sensingDenied = authorization[.worldSensing] == .denied
            guard authorization[.worldSensing] == .allowed else { return }
            let planes = PlaneDetectionProvider(alignments: [.horizontal, .vertical])
            do {
                try await session.run([planes])
            } catch {
                guard !Task.isCancelled, observing == token else { return }
                session.stop()
                do { try await Task.sleep(for: .seconds(delay)) } catch { return }
                delay = min(15, delay * 2)
                continue
            }
            guard !Task.isCancelled, observing == token else { return }
            provider = planes
            for await update in planes.anchorUpdates {
                guard !Task.isCancelled, observing == token else { return }
                let id = update.anchor.id
                surfaces[id] = update.event == .removed ? nil : BoardSurface(update.anchor)
                // A plane may first be identified while a player holds still.
                if let heldBoard { self.update(heldBoard) }
            }
            return
        }
        #endif
    }
}
