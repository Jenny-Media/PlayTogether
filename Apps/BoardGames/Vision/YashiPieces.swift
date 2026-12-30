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
        case chessMedallion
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

    // Share the raised height with the symbols attached to the pieces.
    static let lift: CGFloat = 0.11
    // Measured from the board, including the placement offset. See YashiTests.
    static let gomokuMarkHeight: CGFloat = 0.41
    // Scoring marks and hit regions share a plane just above the shell.
    static let goScoringHeight: CGFloat = 0.46
    // Keep the ray to a neighboring landing clear, even when the artwork
    // rises on selection. These are interaction depths, in grid steps.
    static let diskHitHeight: CGFloat = 0.16
    static let marbleHitHeight: CGFloat = 0.15
    static let tileHitHeight: CGFloat = 0.15
    // A lifted pawn can hide the very next square at table height.
    static func chessLift(_ kind: ChessKind) -> CGFloat { kind == .pawn ? 0.01 : lift }
    static let chessDepth: CGFloat = 0.72
    var tabletop = false

    // Compact sculptures keep the far rank legible in a tilted view.
    var depthScale: Float {
        if case .chess = kind { return tabletop ? Float(Self.chessDepth) : 0.90 }
        return 1
    }

    func position(in size: CGSize) -> SIMD3<Float> {
        let lift: CGFloat
        if tabletop, case .chess(let piece) = kind { lift = Self.chessLift(piece.kind) }
        else { lift = Self.lift }
        return [Float(center.x - size.width / 2), Float(size.height / 2 - center.y),
                Float(self.size.height * (0.01 + (raised ? lift : 0)))]
    }
}

/// Dimensions in the model library are fractions of a cell. Mesh prototypes
/// contain no game, network, player, rank or move data.
@MainActor final class YashiModels {
    static let shared = YashiModels()
    private var masters = [YashiPiece.Kind: Entity]()
    private let ball = MeshResource.generateSphere(radius: 0.5)
    private let cube = MeshResource.generateBox(size: 1, cornerRadius: 0.065)
    private lazy var knightHead = YashiCraft.knightHead()
    private lazy var battlement = MeshResource.generateBox(size: 1, cornerRadius: 0.16)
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
            root.addChild(YashiCraft.pebble(black: black))
        case .disk:
            let pearwood = UIColor(rgb: 0xdaa463)
            drum(root, 0.87, 0.19, 0.095, pearwood)
            drum(root, 0.80, 0.012, 0.196, pearwood)
        case .chessMedallion:
            drum(root, 0.86, 0.16, 0.08, walnut)
            drum(root, 0.87, 0.028, 0.092, brass)
            drum(root, 0.85, 0.055, 0.17, ivory)
        case .tile(let owner):
            let palette = YashiCase.tileColors
            let tint = owner.flatMap { palette.indices.contains($0) ? palette[$0] : nil }
            let color = UIColor(rgb: tint ?? YashiCase.coveredColor)
            part(root, cube, [0.88, 0.80, 0.19], [0, 0, 0.095], color)
        case .marble(let seat):
            let palette = YashiCase.marbleColors
            let color = palette.indices.contains(seat) ? UIColor(rgb: palette[seat]) : ivory
            part(root, ball, [0.77, 0.77, 0.77], [0, 0, 0.29], color)
        case .chess(let piece):
            chess(piece, root)
            // Let the upper silhouettes clear the near rank at sitting height.
            let profile = Entity()
            for part in Array(root.children) {
                part.removeFromParent()
                profile.addChild(part)
            }
            profile.orientation = simd_quatf(angle: -0.18, axis: [1,0,0])
            root.addChild(profile)
        }
        masters[kind] = root
        return root.clone(recursive: true)
    }

    @discardableResult
    private func part(_ parent: Entity, _ mesh: MeshResource, _ scale: SIMD3<Float>,
                      _ position: SIMD3<Float>, _ color: UIColor) -> ModelEntity {
        let material = YashiCraft.finish(color, roughness: 0.28, wood: color == walnut, metal: color == brass)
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
        let r = width * 0.5
        let waist = r * (piece.kind == .rook ? 0.6 : 0.38)
        let profile: YashiCraft.Profile = [
            (0,0), (r * 0.90,0), (r,0.042), (r,0.087), (r * 0.93,0.112),
            (r * 0.92,0.13), (r * 0.88,0.162), (r * 0.64,0.21), (r * 0.65,0.24),
            (waist + 0.032,0.27), (waist, height * 0.72), (waist, height - 0.07),
            (r * 0.68,height - 0.035), (r * 0.79,height), (r * 0.68,height + 0.032),
            (r * 0.40, height + 0.045), (0,height + 0.045)
        ]
        part(root, YashiCraft.turned(profile, sides: 28), [1,1,1], [0,0,0], c)
        let trim = piece.side == .white ? walnut : brass
        drum(root, width * 0.97, 0.027, 0.109, trim)
        drum(root, width * 0.67, 0.032, height + 0.038, trim)
        switch piece.kind {
        case .pawn:
            part(root, ball, [0.42, 0.42, 0.41], [0, 0, height + 0.195], c)
        case .rook:
            // A recessed contrasting center and rounded battlements keep the
            // castle recognizable even against the light squares.
            let turret = YashiCraft.turned([(0,0),(0.265,0),(0.323,0.052),(0.331,0.119),
                                            (0.319,0.132),(0.188,0.132),(0.18,0.102),(0,0.102)], sides: 40)
            part(root, turret, [1,1,1], [0,0,height + 0.035], c)
            drum(root, 0.662, 0.025, height + 0.125, trim)
            drum(root, 0.407, 0.026, height + 0.164, trim)
            for i in 0..<6 {
                let a = Float(i) * .pi / 3
                let block = part(root, battlement, [0.139, 0.164, 0.126],
                                 [cos(a) * 0.253, sin(a) * 0.253, height + 0.207], c)
                block.orientation = simd_quatf(angle: a, axis: [0, 0, 1])
            }
        case .bishop:
            // Two turned caps around an oblique axis leave a genuine
            // recessed groove across the mitre. It survives a quarter turn.
            let mitre = Entity()
            mitre.position.z = height + 0.244
            mitre.scale = [0.218,0.218,0.30]
            root.addChild(mitre)
            let axis = Entity()
            axis.orientation = simd_quatf(from: [0,0,1], to: simd_normalize(SIMD3<Float>(0.72,-0.62,0.31)))
            mitre.addChild(axis)
            let lower = YashiCraft.turned([(0,-1),(0.53,-0.85),(0.86,-0.51),(0.976,-0.21),
                                           (1,0),(0.981,0.17),(0.955,0.195),(0.73,0.195),(0,0.185)], sides: 32)
            let upper = YashiCraft.turned([(0,0.415),(0.87,0.415),(0.893,0.443),(0.8,0.6),
                                           (0.57,0.815),(0.32,0.946),(0,1)], sides: 32)
            part(axis, lower, [1,1,1], [0,0,0], c)
            part(axis, upper, [1,1,1], [0,0,0], c)
            drum(axis, 1.63, 0.263, 0.3, trim)
            part(root, ball, [0.123, 0.123, 0.123], [0, 0, height + 0.547], brass)
        case .knight:
            let carving = Entity()
            carving.position.z = height + 0.039
            carving.orientation = simd_quatf(angle: -0.31, axis: [0,0,1])
            root.addChild(carving)
            part(carving, knightHead, [1,1,1], [0,0,0], c)
            let mane = part(carving, ball, [0.13,0.14,0.52], [-0.222,0,0.278], trim)
            mane.orientation = simd_quatf(angle: -0.086, axis: [0,1,0])
            for sign: Float in [-1, 1] {
                let ear = part(carving, ball, [0.088,0.074,0.206], [-0.101,0.079 * sign,0.545], c)
                ear.orientation = simd_quatf(angle: -0.36, axis: [0,1,0])
                part(carving, ball, [0.052,0.048,0.058], [0.054,0.133 * sign,0.428], trim)
                part(carving, ball, [0.033,0.023,0.023], [0.328,0.078 * sign,0.251], trim)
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

    private var cuts: [YashiOutline: MeshResource] = [:]

    func base(outline: YashiOutline? = nil) -> Entity {
        if let outline {
            let mesh = cuts[outline] ?? outline.extrusion()
            cuts[outline] = mesh
            let body = Entity()
            part(body, mesh, [1,1,0.58], [0,0,-0.31], ivory)
            part(body, mesh, [0.997,0.997,0.06], [0,0,-0.62], brass)
            part(body, mesh, [0.989,0.989,0.46], [0,0,-0.87], walnut)
            return body
        }
        let body = Entity()
        let leaf = MeshResource.generateBox(size: [0.983,0.987,0.05], cornerRadius: 0.024)
        let honey = UIColor(red: 0.95, green: 0.89, blue: 0.80, alpha: 1)
        let rim = ModelEntity(mesh: leaf, materials: [YashiCraft.finish(honey, roughness: 0.35, wood: true)])
        rim.scale = [1,1,13.6]
        rim.position.z = -0.36
        body.addChild(rim)
        part(body, leaf, [0.994,0.994,10.88], [0,0,-0.92], walnut)
        part(body, leaf, [0.996,0.996,1.25], [0,0,-0.68], brass)
        return body
    }
}

/// Meshes have a common Z-up grid space. Each board owns its entities and light
/// receivers. Only immutable meshes and materials are shared between windows.
@MainActor struct YashiAtelier {
    static let shared = load("BoardAtelier")
    static let go = load("GoTable")

    private static func load(_ name: String) -> Task<YashiAtelier?, Never> {
        Task { @MainActor in
            let light = YashiCase.studioLight
            guard let url = Bundle.main.url(forResource: name, withExtension: "usdz"),
                  let library = try? await Entity(contentsOf: url) else { return nil }
            YashiCase.tuneFinish(library)
            return YashiAtelier(library: library, goban: name == "GoTable", light: await light.value)
        }
    }

    private let library: Entity
    let goban: Bool
    let light: EnvironmentResource?

    private func prototype(_ name: String) -> ModelEntity? {
        // A USD Xform may wrap a Mesh. The authoring script exports the
        // geometry in local coordinates, with every object transform reset.
        func mesh(_ entity: Entity) -> ModelComponent? {
            if let model = entity.components[ModelComponent.self] { return model }
            for child in entity.children {
                if let model = mesh(child) { return model }
            }
            return nil
        }
        guard let part = library.findEntity(named: name), let model = mesh(part) else { return nil }
        let instance = ModelEntity()
        instance.name = name
        instance.model = model
        return instance
    }

    func board(_ outline: YashiOutline?) -> ModelEntity? {
        if goban { return prototype("Goban") }
        return switch outline {
        case .star: prototype("StarBoard")
        case .cross: prototype("CrossBoard")
        case nil: prototype("SquareBoard")
        }
    }

    func bowl(black: Bool) -> ModelEntity? {
        prototype(black ? "GoSlateBowl" : "GoShellBowl")
    }

    func piece(_ kind: YashiPiece.Kind) -> ModelEntity? {
        switch kind {
        case .stone(let black):
            if goban { return prototype(black ? "GoSlate" : "GoShell") }
            return prototype(black ? "Slate" : "ShellStone")
        case .disk: return prototype("PearDisk")
        case .chessMedallion: return prototype("ChessMedallion")
        case .tile(let seat): return prototype(seat.map { "Block\($0)" } ?? "Concealed")
        case .marble(let seat): return prototype("Marble\(seat)")
        case .chess(let piece):
            return prototype(piece.modelName)
        }
    }
}

extension EnvironmentValues {
    // A magnifier, moving tile or drag proxy still needs its complete face.
    @Entry var yashiInscriptionOnly = false
}

/// A RealityView attachment is its own hosting hierarchy. Report piece
/// positions directly instead of relying on a preference crossing that boundary.
@MainActor @Observable final class FreePieceProjection {
    var pieces = [YashiPiece]()
}

extension EnvironmentValues {
    @Entry var freeProjection: FreePieceProjection?
}

struct YashiRelief: View {
    @Environment(\.freeProjection) private var projection
    let pieces: [YashiPiece]
    var goban = false
    var margin: CGFloat = 0
    var outline: YashiOutline?
    @Environment(\.physicalMetrics) private var metrics

    var body: some View {
        if let projection {
            Color.clear
                .onChange(of: pieces, initial: true) {
                    if projection.pieces != pieces { projection.pieces = pieces }
                }
                .allowsHitTesting(false).accessibilityHidden(true)
        } else { windowModels }
    }

    private var windowModels: some View {
        GeometryReader { proxy in
            YashiContactShadows(pieces: pieces)
            RealityView { content in
                let layer = await YashiModelLayer.atelierLayer(goban: goban)
                content.add(layer)
                content.add(YashiCraft.windowLight())
            } update: { content in
                guard let layer = content.entities.first(where: { $0 is YashiModelLayer }) as? YashiModelLayer else { return }
                let size = proxy.size
                guard size.width > 0, size.height > 0 else { return }
                // RealityView already centers its entity origin and applies
                // the ancestors' transforms. A converted frame would include
                // the miniature's rotation and distort the point scale.
                layer.scale = .init(repeating: Float(metrics.convert(CGFloat(1), to: .meters)))
                layer.display(pieces, in: size, margin: margin, outline: outline)
            } placeholder: {
                // Keep a restored position legible while the model library loads.
                if goban {
                    ForEach(pieces.indices, id: \.self) { i in
                        let piece = pieces[i]
                        if case .stone(let black) = piece.kind {
                            Image(black ? "GoSlate" : "GoShell").resizable()
                                .frame(width: piece.size.width * 0.93, height: piece.size.width * 0.93)
                                .opacity(piece.ghost ? 0.48 : 1)
                                .position(piece.center)
                        }
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

@MainActor final class YashiModelLayer: Entity {
    private var kit: YashiAtelier?

    static func atelierLayer(goban: Bool = false) async -> YashiModelLayer {
        let layer = YashiModelLayer()
        layer.kit = await (goban ? YashiAtelier.go : YashiAtelier.shared).value
        if let light = layer.kit?.light {
            var studio = ImageBasedLightComponent(source: .single(light), intensityExponent: 0.82)
            studio.inheritsRotation = false
            layer.components.set(studio)
        }
        return layer
    }

    private func studioPiece(_ kind: YashiPiece.Kind) -> ModelEntity? {
        guard let model = kit?.piece(kind) else { return nil }
        if kit?.light != nil {
            model.components.set(EnvironmentLightingConfigurationComponent(environmentLightingWeight: 0.055))
            model.components.set(ImageBasedLightReceiverComponent(imageBasedLight: self))
        }
        return model
    }

    private var previous: [CGPointKey: (YashiPiece, Entity)] = [:]
    private var slab: Entity?
    private var cut: YashiOutline?
    private var dense: [Bool: Entity] = [:]
    private var lastSize: CGSize = .zero
    private var lastMargin: CGFloat = 0
    private var lastExtraHeight: CGFloat = 0
    private var lastPieces: [YashiPiece]?

    // Exact grid coordinates give stable identity even when several stones
    // disappear together or the local viewer scrubs back through a capture.
    private struct CGPointKey: Hashable {
        let x, y: CGFloat
        init(_ p: CGPoint) { x = p.x; y = p.y }
    }

    func display(_ pieces: [YashiPiece], in size: CGSize, margin: CGFloat, outline: YashiOutline? = nil,
                 extraHeight: CGFloat = 0) {
        guard lastSize != size || lastMargin != margin || lastPieces != pieces ||
              cut != outline || lastExtraHeight != extraHeight else { return }
        lastExtraHeight = extraHeight
        lastSize = size
        lastMargin = margin
        lastPieces = pieces
        if slab == nil || cut != outline {
            slab?.removeFromParent()
            let board = kit?.board(outline) ?? YashiModels.shared.base(outline: outline)
            slab = board
            addChild(board)
            cut = outline
        }
        if kit?.goban == true {
            slab?.scale = SIMD3(repeating: Float(size.width))
            // Leave a thin separation between the solid wood and the live grid.
            slab?.position.z = -0.5
        } else {
            slab?.scale = [Float(size.width + margin * 2), Float(size.height + margin * 2 + extraHeight),
                          Float((min(size.width, size.height) + 2 * margin) * 0.096) / (outline == nil ? 1.192 : 1.10)]
        }
        for model in dense.values { model.removeFromParent() }
        dense.removeAll(keepingCapacity: true)
        var groups = [Bool: [Transform]]()
        var remaining = previous
        previous.removeAll(keepingCapacity: true)
        for item in pieces {
            if pieces.count >= 12, !item.ghost, case .stone(let black) = item.kind {
                let scale = SIMD3<Float>(repeating: Float(item.size.width))
                groups[black, default: []].append(Transform(scale: scale, rotation: .init(angle: 0, axis: [0,0,1]),
                                                            translation: item.position(in: size)))
                continue
            }
            let key = CGPointKey(item.center)
            let existing = remaining.removeValue(forKey: key)
            let model: Entity
            if let existing, existing.0.kind == item.kind {
                model = existing.1
            } else {
                existing?.1.removeFromParent()
                model = studioPiece(item.kind) ?? YashiModels.shared.model(for: item.kind)
                addChild(model)
            }
            model.position = item.position(in: size)
            // Keep the authored depth, inscription plane and input targets.
            let face: Float = item.kind == .disk ? Float(XiangqiInk.diameter / 0.87) : 1
            model.scale = [Float(item.size.width) * face, Float(item.size.height) * face,
                           Float(item.size.height) * item.depthScale]
            if item.ghost { model.components.set(OpacityComponent(opacity: 0.48)) }
            else { model.components.remove(OpacityComponent.self) }
            previous[key] = (item, model)
        }
        remaining.values.forEach { $0.1.removeFromParent() }
        for (black, transforms) in groups {
            let model = YashiCraft.pebbles(black: black, stones: transforms,
                                           authored: studioPiece(.stone(black: black)))
            dense[black] = model
            addChild(model)
        }
    }
}
