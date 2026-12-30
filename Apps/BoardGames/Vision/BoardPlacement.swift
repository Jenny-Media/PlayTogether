import RealityKit
import simd
import SwiftUI

/// Board-local +Z faces the player. The immersive space's +Y is always up,
/// regardless of the chosen Apple environment or the wearer's head tilt.
enum BoardAlignment {
    case horizontal, vertical

    private static let up = SIMD3<Float>(0, 1, 0)

    /// Preserve the heading of the bottom edge across both commands.
    /// If that edge points straight up, use the face as the heading instead.
    func orientation(from rotation: simd_quatf) -> simd_quatf {
        let edge = rotation.act([1,0,0])
        var right = SIMD3<Float>(edge.x, 0, edge.z)
        if length_squared(right) < 0.0001 {
            right = cross(Self.up, rotation.act([0,0,1]))
        }
        right = normalize(right)
        let forward = cross(right, Self.up)
        let axes = self == .horizontal ? (right, -forward, Self.up) : (right, Self.up, forward)
        return simd_quatf(simd_float3x3(columns: axes))
    }

    /// Only correct small errors. For upright boards preserve an intentional
    /// roll (even landscape) and straighten the top edge only when close.
    static func assisted(_ rotation: simd_quatf) -> (rotation: simd_quatf, aligned: Bool) {
        let normal = rotation.act([0,0,1])
        // Leave the underside freely inspectable. Its normal may have no
        // horizontal projection at all when the board is upside down.
        guard normal.y >= -0.5 else { return (rotation, false) }
        let level = normal.y > 0.5
        let target = level ? up : normalize(SIMD3<Float>(normal.x, 0, normal.z))
        let error = acos(min(1, max(-1, dot(normal, target))))
        let amount = strength(error)
        guard amount > 0 else { return (rotation, false) }
        var result = simd_quatf(from: normal, to: target) * rotation
        if !level {
            let roll = acos(min(1, max(-1, dot(result.act([0,1,0]), up))))
            let straighten = strength(roll)
            if straighten > 0 {
                result = simd_slerp(result, vertical.orientation(from: result), straighten)
            }
        }
        return (simd_slerp(rotation, result, amount), amount == 1)
    }

    private static func strength(_ radians: Float) -> Float {
        // Flat through 5°, smoothly back to one-to-one movement at 11°.
        let t = min(1, max(0, (11 - radians * 180 / .pi) / 6))
        return t * t * (3 - 2 * t)
    }
}

@MainActor final class BoardPlacement {
    static let key = "vision.smartAlignment"

    // RealityKit owns the raw manipulation transform. Keep the complete board,
    // including the hit targets, together under one visual correction.
    let content = Entity()
    let ready = Entity()
    var clearanceOffset: (Transform) -> SIMD3<Float> = { _ in .zero }
    private weak var heldBoard: Entity?
    private var initialRotation: simd_quatf?
    private var rotated = false
    private var releasedRotation: simd_quatf?
    private var settling: AnimationPlaybackController?
    var holding: Bool { heldBoard != nil }

    init(width: Float, height: Float) {
        ready.isEnabled = false
        content.addChild(ready)
        let tint = UnlitMaterial(color: .init(red: 0.36, green: 1, blue: 0.82, alpha: 1))
        for x: Float in [-1, 1] {
            for y: Float in [-1, 1] {
                for horizontal in [true, false] {
                    let size: SIMD3<Float> = horizontal ? [0.068,0.009,0.003] : [0.009,0.068,0.003]
                    let cap = ModelEntity(mesh: .generateBox(size: size, cornerRadius: 0.0015), materials: [tint])
                    cap.position = [x * (width - size.x - 0.006) / 2,
                                    y * (height - size.y - 0.006) / 2, 0.003]
                    ready.addChild(cap)
                }
            }
        }
    }

    func align(_ board: Entity, to alignment: BoardAlignment, animated: Bool) {
        guard board.isEnabled, board.components.has(ManipulationComponent.self), !holding else { return }
        cancel()
        var pose = board.transform
        pose.rotation = alignment.orientation(from: pose.rotation)
        pose.translation += clearanceOffset(pose)
        if animated && board.scene != nil {
            settling = board.move(to: pose, relativeTo: board.parent, duration: 0.22, timingFunction: .easeInOut)
        } else {
            board.transform = pose
        }
    }

    func begin(_ board: Entity, automatic: Bool = true) {
        cancel()
        heldBoard = board
        initialRotation = automatic ? board.orientation : nil
    }

    func update(_ board: Entity) {
        guard heldBoard === board, releasedRotation == nil, board.scale.min() > 0 else { return }
        // Preview the whole board at its reachable position without fighting
        // RealityKit's raw transform, even with rotation assist switched off.
        defer {
            var pose = board.transform
            pose.rotation *= content.orientation
            content.position = board.orientation.inverse.act(clearanceOffset(pose)) / board.scale
        }
        guard let initialRotation else { return }
        // Translating or resizing a previously tilted board must leave it tilted.
        if !rotated {
            guard abs(simd_dot(board.orientation.vector, initialRotation.vector)) < cos(Float.pi / 720) else { return }
            rotated = true
        }
        let result = BoardAlignment.assisted(board.orientation)
        content.orientation = board.orientation.inverse * result.rotation
        ready.isEnabled = result.aligned
    }

    func release(cancelled: Bool) {
        guard !cancelled, let heldBoard else { cancel(); return }
        update(heldBoard)
        releasedRotation = heldBoard.orientation * content.orientation
    }

    func end(_ board: Entity) {
        // RealityKit may supply a final transform after WillRelease.
        if heldBoard === board, let releasedRotation {
            if rotated { board.orientation = releasedRotation }
            board.position += clearanceOffset(board.transform)
        }
        cancel()
    }

    func cancel() {
        settling?.stop()
        settling = nil
        heldBoard = nil
        initialRotation = nil
        rotated = false
        releasedRotation = nil
        content.position = .zero
        content.orientation = simd_quatf(angle: 0, axis: [1,0,0])
        ready.isEnabled = false
    }
}
