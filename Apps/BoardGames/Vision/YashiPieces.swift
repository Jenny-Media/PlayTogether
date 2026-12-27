import BoardKit
import ChessCore
import RealityKit
import SwiftUI

/// Only projected, screen-visible values cross into RealityKit. Junqi faces,
/// including their accessibility descriptions, stay in JunqiRailBoard.
struct YashiPiece: Equatable {
    enum Kind: Hashable {
        case stone(black: Bool)
        case chess(ChessPiece)
        case disk
        case tile(Int?)
        case marble(Int)
    }

    let kind: Kind
    let center: CGPoint
    let size: CGSize
    var raised: Bool
    var ghost: Bool

    init(_ kind: Kind, _ center: CGPoint, _ unit: CGFloat, height: CGFloat? = nil,
         raised: Bool = false, ghost: Bool = false) {
        self.kind = kind
        self.center = center
        self.size = CGSize(width: unit, height: height ?? unit)
        self.raised = raised
        self.ghost = ghost
    }

    // Compact sculptures keep the far rank legible in a tilted view.
    var depthScale: Float {
        if case .chess = kind { return 0.68 }
        return 1
    }

    func position(in size: CGSize) -> SIMD3<Float> {
        [Float(center.x - size.width / 2), Float(size.height / 2 - center.y),
         Float(self.size.height * (raised ? 0.12 : 0.01))]
    }
}

/// Dimensions in the model library are fractions of a cell. Mesh prototypes
/// contain no game, network, player, rank or move data.
@MainActor final class YashiModels {
    static let shared = YashiModels()
    private var masters = [YashiPiece.Kind: Entity]()
    private let ball = MeshResource.generateSphere(radius: 0.5)
    private let cube = MeshResource.generateBox(size: 1, cornerRadius: 0.065)
    private let cylinder = MeshResource.generateCylinder(height: 1, radius: 0.5)
    private let ivory = UIColor(red: 0.97, green: 0.90, blue: 0.73, alpha: 1)
    private let ink = UIColor(red: 0.12, green: 0.105, blue: 0.10, alpha: 1)
    private let brass = UIColor(red: 0.87, green: 0.61, blue: 0.25, alpha: 1)
    private let walnut = UIColor(red: 0.34, green: 0.15, blue: 0.065, alpha: 1)

    func model(for kind: YashiPiece.Kind) -> Entity {
        if let master = masters[kind] { return master.clone(recursive: true) }
        let root = Entity()
        switch kind {
        case .stone(let black):
            part(root, ball, [0.9, 0.9, 0.36], [0, 0, 0.18], black ? ink : ivory)
        case .disk:
            drum(root, 0.86, 0.16, 0.08, walnut)
            drum(root, 0.87, 0.028, 0.092, brass)
            drum(root, 0.85, 0.055, 0.17, ivory)
        case .tile(let owner):
            let color = owner.map { UIColor(StarMark.forSeat($0).color) } ?? UIColor(red: 0.08, green: 0.15, blue: 0.14, alpha: 1)
            part(root, cube, [0.88, 0.80, 0.19], [0, 0, 0.095], color)
        case .marble(let seat):
            part(root, ball, [0.77, 0.77, 0.77], [0, 0, 0.29], UIColor(StarMark.forSeat(seat).color))
        case .chess(let piece):
            chess(piece, root)
        }
        masters[kind] = root
        return root.clone(recursive: true)
    }

    @discardableResult
    private func part(_ parent: Entity, _ mesh: MeshResource, _ scale: SIMD3<Float>,
                      _ position: SIMD3<Float>, _ color: UIColor) -> ModelEntity {
        let material = SimpleMaterial(color: color, roughness: 0.29, isMetallic: color == brass)
        let m = ModelEntity(mesh: mesh, materials: [material])
        m.position = position
        m.scale = scale
        parent.addChild(m)
        return m
    }

    private func drum(_ root: Entity, _ width: Float, _ height: Float, _ z: Float, _ color: UIColor) {
        let disk = part(root, cylinder, [width, height, width], [0, 0, z], color)
        disk.orientation = simd_quatf(angle: .pi / 2, axis: [1, 0, 0])
    }

    private func chess(_ piece: ChessPiece, _ root: Entity) {
        let c = piece.side == .white ? ivory : ink
        let height: Float = switch piece.kind {
        case .pawn: 0.47
        case .rook: 0.62
        case .bishop: 0.76
        case .knight: 0.56
        case .queen: 0.88
        case .king: 0.94
        }
        let width: Float = piece.kind == .pawn ? 0.59 : 0.74
        drum(root, width, 0.10, 0.05, c)
        drum(root, width * 0.96, 0.026, 0.11, brass)
        part(root, ball, [width * 0.96, width * 0.96, 0.26], [0, 0, 0.135], c)
        drum(root, width * 0.73, 0.05, 0.225, c)
        drum(root, width * (piece.kind == .rook ? 0.61 : 0.43), height - 0.20, (height + 0.20) / 2, c)
        part(root, ball, [width * 0.68, width * 0.68, height * 0.63], [0, 0, height * 0.38], c)
        drum(root, width * 0.76, 0.074, height, c)
        drum(root, width * 0.62, 0.026, height + 0.047, brass)
        switch piece.kind {
        case .pawn:
            part(root, ball, [0.42, 0.42, 0.41], [0, 0, height + 0.195], c)
        case .rook:
            drum(root, 0.64, 0.12, height + 0.09, c)
            for i in 0..<6 {
                let a = Float(i) * .pi / 3
                let block = part(root, cube, [0.14, 0.18, 0.17], [cos(a) * 0.245, sin(a) * 0.245, height + 0.19], c)
                block.orientation = simd_quatf(angle: a, axis: [0, 0, 1])
            }
        case .bishop:
            part(root, ball, [0.41, 0.41, 0.53], [0, 0, height + 0.23], c)
            part(root, ball, [0.14, 0.14, 0.14], [0, 0, height + 0.51], brass)
        case .knight:
            let neck = part(root, ball, [0.39, 0.35, 0.73], [-0.08, 0, height + 0.14], c)
            neck.orientation = simd_quatf(angle: -0.28, axis: [0, 1, 0])
            let muzzle = part(root, ball, [0.61, 0.31, 0.33], [0.06, 0, height + 0.37], c)
            muzzle.orientation = simd_quatf(angle: 0.37, axis: [0, 1, 0])
            for sign: Float in [-1, 1] {
                part(root, ball, [0.13, 0.10, 0.23], [-0.14, 0.075 * sign, height + 0.55], c)
                part(root, ball, [0.055, 0.055, 0.055], [0.04, 0.15 * sign, height + 0.42], brass)
            }
        case .queen:
            part(root, ball, [0.48, 0.48, 0.42], [0, 0, height + 0.21], c)
            for i in 0..<8 {
                let a = Float(i) * .pi / 4
                part(root, ball, [0.11, 0.11, 0.22], [cos(a) * 0.23, sin(a) * 0.23, height + 0.34], brass)
            }
            part(root, ball, [0.16, 0.16, 0.16], [0, 0, height + 0.46], c)
        case .king:
            part(root, ball, [0.50, 0.50, 0.40], [0, 0, height + 0.20], c)
            part(root, cube, [0.103, 0.103, 0.40], [0, 0, height + 0.51], brass)
            part(root, cube, [0.33, 0.103, 0.10], [0, 0, height + 0.57], brass)
        }
    }

    func base() -> Entity {
        let body = Entity()
        part(body, cube, [1, 1, 0.94], [0, 0, -0.51], walnut)
        part(body, cube, [1.002, 1.002, 0.065], [0, 0, -0.48], brass)
        return body
    }
}

/// The glass window owns one set of real SwiftUI input targets. RealityKit
/// contributes depth without creating a second set of gestures or AX elements.
struct YashiRelief: View {
    let pieces: [YashiPiece]
    var margin: CGFloat = 0
    @Environment(\.physicalMetrics) private var metrics

    var body: some View {
        GeometryReader { proxy in
            RealityView { content in
                content.add(YashiModelLayer())
            } update: { content in
                guard let layer = content.entities.first as? YashiModelLayer else { return }
                let size = proxy.size
                guard size.width > 0, size.height > 0 else { return }
                // RealityView already centers its entity origin and applies
                // the ancestors' transforms. A converted frame would include
                // the miniature's rotation and distort the point scale.
                layer.scale = .init(repeating: Float(metrics.convert(CGFloat(1), to: .meters)))
                layer.display(pieces, in: size, margin: margin)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

@MainActor final class YashiModelLayer: Entity {
    private var previous: [CGPointKey: (YashiPiece, Entity)] = [:]
    private let slab = YashiModels.shared.base()

    // Exact grid coordinates give stable identity even when several stones
    // disappear together or the local viewer scrubs back through a capture.
    private struct CGPointKey: Hashable {
        let x, y: CGFloat
        init(_ p: CGPoint) { x = p.x; y = p.y }
    }

    required init() {
        super.init()
        addChild(slab)
    }

    func display(_ pieces: [YashiPiece], in size: CGSize, margin: CGFloat) {
        slab.scale = [Float(size.width + margin * 2), Float(size.height + margin * 2),
                      Float(min(size.width, size.height) * 0.05)]
        var remaining = previous
        previous.removeAll(keepingCapacity: true)
        for item in pieces {
            let key = CGPointKey(item.center)
            let existing = remaining.removeValue(forKey: key)
            let model: Entity
            if let existing, existing.0.kind == item.kind {
                model = existing.1
            } else {
                existing?.1.removeFromParent()
                model = YashiModels.shared.model(for: item.kind)
                addChild(model)
            }
            model.position = item.position(in: size)
            model.scale = [Float(item.size.width), Float(item.size.height), Float(item.size.height) * item.depthScale]
            if item.ghost { model.components.set(OpacityComponent(opacity: 0.48)) }
            else { model.components.remove(OpacityComponent.self) }
            previous[key] = (item, model)
        }
        remaining.values.forEach { $0.1.removeFromParent() }
    }
}
