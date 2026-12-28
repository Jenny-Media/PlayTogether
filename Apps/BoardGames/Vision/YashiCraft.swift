import BoardKit
import RealityKit
import SwiftUI

/// A turned profile in the board's own coordinates. Z points toward the viewer.
/// Walk up the outside, over the lip and back down the inside for an open bowl.
@MainActor enum YashiCraft {
    typealias Profile = [(radius: Float, height: Float)]

    static func turned(_ profile: Profile, sides: Int) -> MeshResource {
        var descriptor = MeshDescriptor(name: "Turned wood and stone")
        var positions = [SIMD3<Float>]()
        var normals = [SIMD3<Float>]()
        var uvs = [SIMD2<Float>]()
        var indices = [UInt32]()
        for (j, point) in profile.enumerated() {
            let before = profile[max(0, j - 1)]
            let after = profile[min(profile.count - 1, j + 1)]
            let d = simd_normalize(SIMD2(after.radius - before.radius, after.height - before.height))
            for i in 0...sides {
                let longitude = Float(i) / Float(sides)
                let a = longitude * 2 * .pi
                positions.append([point.radius * cos(a), point.radius * sin(a), point.height])
                normals.append([d.y * cos(a), d.y * sin(a), -d.x])
                uvs.append([longitude, Float(j) / Float(profile.count - 1)])
                if j > 0, i > 0 {
                    let k = UInt32(j * (sides + 1) + i)
                    let p = k - UInt32(sides + 1)
                    indices += [p-1, p, k, p-1, k, k-1]
                }
            }
        }
        descriptor.positions = .init(positions)
        descriptor.normals = .init(normals)
        descriptor.textureCoordinates = .init(uvs)
        descriptor.primitives = .triangles(indices)
        return mesh(descriptor)
    }

    /// Sweep oval sections along the nose, forehead and back of a knight.
    /// The curved bridge and poll are continuous at every viewing angle.
    static func knightHead() -> MeshResource {
        // Center X, center Z, radius across the face, radius in the profile,
        // and angle of the cross-section. Z increases up from the collar.
        let sections: [(Float,Float,Float,Float,Float)] = [
            (-0.02,0.008,0.01,0.015,0),
            (-0.036,0.034,0.167,0.189,0),
            (-0.057,0.107,0.156,0.180,0.02),
            (-0.091,0.205,0.129,0.148,0.09),
            (-0.100,0.294,0.136,0.139,0.36),
            (-0.079,0.354,0.144,0.148,0.88),
            (-0.034,0.387,0.155,0.158,1.35),
            (0.042,0.385,0.146,0.154,1.67),
            (0.119,0.367,0.128,0.127,1.98),
            (0.196,0.308,0.103,0.098,2.19),
            (0.252,0.269,0.093,0.094,2.16),
            (0.299,0.245,0.098,0.101,2.06),
            (0.342,0.226,0.081,0.084,1.99),
            (0.370,0.214,0.047,0.056,1.99),
            (0.378,0.211,0.002,0.002,1.99)
        ]
        var descriptor = MeshDescriptor(name: "Carved knight")
        var vertices = [SIMD3<Float>]()
        var indices = [UInt32]()
        let sides = 24
        for (i, section) in sections.enumerated() {
            let (x, z, width, radius, tilt) = section
            for j in 0..<sides {
                let a = Float(j) * 2 * .pi / Float(sides)
                vertices.append([x + radius * cos(a) * cos(tilt), width * sin(a),
                                 z - radius * cos(a) * sin(tilt)])
                if i > 0 {
                    let a = UInt32(i * sides + j), b = UInt32(i * sides + (j + 1) % sides)
                    let c = a - UInt32(sides), d = b - UInt32(sides)
                    indices += [c, d, b, c, b, a]
                }
            }
        }
        var normals = [SIMD3<Float>](repeating: .zero, count: vertices.count)
        for i in stride(from: 0, to: indices.count, by: 3) {
            let a = Int(indices[i]), b = Int(indices[i + 1]), c = Int(indices[i + 2])
            let normal = simd_cross(vertices[b] - vertices[a], vertices[c] - vertices[a])
            normals[a] += normal
            normals[b] += normal
            normals[c] += normal
        }
        descriptor.positions = .init(vertices)
        descriptor.normals = .init(normals.map { simd_normalize($0) })
        descriptor.primitives = .triangles(indices)
        return mesh(descriptor)
    }

    static func mesh(_ descriptor: MeshDescriptor) -> MeshResource {
        do { return try MeshResource.generate(from: [descriptor]) }
        catch {
            assertionFailure("Failed to build \(descriptor.name) \(error)")
            return .generateSphere(radius: 0.45)
        }
    }

    static func image(_ name: String) -> UIImage? {
        guard let path = Bundle.main.path(forResource: name, ofType: "png") else { return nil }
        return UIImage(contentsOfFile: path)
    }
    static let walnut = image("Walnut") ?? grain
    static let walnutMap = try? TextureResource.load(named: "Walnut.png")
    static let grain = image("Kaya") ?? UIImage()
    static let wood = try? TextureResource.load(named: "Kaya.png")
    static func finish(_ color: UIColor, roughness: Float, wood: Bool = false,
                       metal: Bool = false) -> PhysicallyBasedMaterial {
        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(tint: color)
        if wood, let texture = self.wood { material.baseColor.texture = .init(texture) }
        material.roughness = .init(floatLiteral: roughness)
        material.metallic = .init(floatLiteral: metal ? 0.72 : 0)
        material.specular = .init(floatLiteral: wood ? 0.25 : 0.52)
        material.clearcoat = .init(floatLiteral: wood ? 0.18 : 0.28)
        material.clearcoatRoughness = .init(floatLiteral: roughness * 0.8)
        return material
    }

    // The very broad crown catches a highlight. The narrow foot meets the contact shadow.
    static let stone = turned([(0,0), (0.19,0), (0.345,0.040), (0.438,0.098),
                               (0.469,0.155), (0.46,0.21), (0.429,0.25),
                               (0.34,0.297), (0.19,0.333), (0,0.347)], sides: 28)
    static func pebble(black: Bool) -> ModelEntity {
        let slate = UIColor(red: 0.118, green: 0.115, blue: 0.121, alpha: 1)
        let shell = UIColor(red: 1, green: 0.985, blue: 0.94, alpha: 1)
        return ModelEntity(mesh: stone, materials: [finish(black ? slate : shell, roughness: black ? 0.36 : 0.31)])
    }

    static func windowLight() -> DirectionalLight {
        let key = DirectionalLight()
        key.light.color = UIColor(red: 1, green: 0.955, blue: 0.888, alpha: 1)
        key.light.intensity = 720
        key.look(at: .zero, from: [-0.65,0.88,0.48], relativeTo: nil)
        return key
    }

    static let vessel = turned([(0,0),(0.28,0),(0.31,0.018),(0.31,0.05),(0.394,0.084),
                               (0.462,0.16),(0.50,0.264),(0.49,0.356),(0.451,0.438),
                               (0.405,0.477),(0.406,0.511),(0.38,0.53),(0.344,0.518),
                               (0.344,0.485),(0.39,0.411),(0.43,0.27),(0.384,0.19),
                               (0.291,0.135),(0,0.12)], sides: 64)
    static let band = turned([(0.451,0.431),(0.456,0.436),(0.444,0.447),(0.433,0.449)], sides: 64)

    static func bowl(black: Bool) -> Entity {
        let dark = UIColor(red: 0.37, green: 0.265, blue: 0.22, alpha: 1)
        let gold = UIColor(red: 0.81, green: 0.6, blue: 0.32, alpha: 1)
        var walnut = finish(dark, roughness: 0.4, wood: true)
        if let map = walnutMap {
            walnut.baseColor = .init(tint: UIColor(white: 0.82, alpha: 1), texture: .init(map))
        }
        walnut.specular = 0.16
        walnut.clearcoat = 0.08
        let root = ModelEntity(mesh: vessel, materials: [walnut])
        let foot = turned([(0,0),(0.30,0),(0.323,0.028),(0.334,0.062)], sides: 56)
        root.addChild(ModelEntity(mesh: foot, materials: [finish(.init(white: 0.092,alpha: 1), roughness: 0.85)]))
        root.addChild(ModelEntity(mesh: band, materials: [finish(gold, roughness: 0.32, metal: true)]))
        var stones = [Transform]()
        // Stagger the rings so stones nest against the ones beneath them.
        for (count, r, h, offset): (Int, Float, Float, Float) in [
            (12, 0.297, 0.315, 0.17),(7, 0.17, 0.33, 0),(1, 0, 0.35, 0),
            (10, 0.262, 0.39, 0.04),(5, 0.13, 0.415, 0.66),(1,0,0.47,0)
        ] {
            for k in 0..<count {
                let a = Float(k) * (2 * .pi / Float(count)) + offset
                var chip = Transform()
                chip.translation = [r * cos(a), r * sin(a), h + 0.012 * sin(a * 4)]
                chip.scale = .init(repeating: 0.151)
                chip.rotation = simd_quatf(angle: 0.3 + 0.18 * sin(a * 9), axis: [sin(a),cos(a),0])
                stones.append(chip)
            }
        }
        root.addChild(pebbles(black: black, stones: stones))
        return root
    }

    /// Fixed bowl clusters and dense ranks share one stone mesh per color.
    /// Fall back to individual models if instance data cannot be allocated.
    static func pebbles(black: Bool, stones: [Transform], authored: ModelEntity? = nil) -> Entity {
        let model = authored ?? pebble(black: black)
        do {
            let data = try LowLevelInstanceData(instanceCount: stones.count)
            data.withMutableTransforms { matrices in
                for i in stones.indices { matrices[i] = stones[i].matrix }
            }
            model.components.set(try MeshInstancesComponent(mesh: model.model?.mesh ?? stone, instances: data))
            return model
        } catch {
            let group = Entity()
            for transform in stones {
                let chip = model.clone(recursive: false)
                chip.transform = transform
                group.addChild(chip)
            }
            return group
        }
    }
}

/// This is separate from the input surface, including when the board is magnified.
struct YashiBowl: View {
    let black: Bool
    var goban = false
    @Environment(\.physicalMetrics) private var metrics

    var body: some View {
        GeometryReader { frame in
            let width = frame.size.width
            ZStack {
                Ellipse()
                    .fill(.radialGradient(colors: [.black.opacity(0.87), .black.opacity(0.72),
                                                   .black.opacity(0.32), .clear],
                                          center: .center, startRadius: width * 0.12, endRadius: width * 0.65))
                    .frame(width: width * 1.3, height: width * 1.3)
                    .offset(x: width * 0.052, y: width * 0.056)
                    .offset(z: 1.8)
                RealityView { content in
                    if goban, let kit = await YashiAtelier.go.value, let bowl = kit.bowl(black: black) {
                        if let light = kit.light {
                            let source = Entity()
                            var studio = ImageBasedLightComponent(source: .single(light), intensityExponent: 0.82)
                            studio.inheritsRotation = false
                            source.components.set(studio)
                            content.add(source)
                            bowl.components.set(EnvironmentLightingConfigurationComponent(environmentLightingWeight: 0.055))
                            bowl.components.set(ImageBasedLightReceiverComponent(imageBasedLight: source))
                        }
                        content.add(bowl)
                    } else {
                        content.add(YashiCraft.bowl(black: black))
                    }
                    content.add(YashiCraft.windowLight())
                } update: { content in
                    let scale = Float(metrics.convert(width, to: .meters))
                    content.entities.first(where: { $0 is ModelEntity })?.scale = .init(repeating: scale)
                }
            }
            // Keep the larger penumbra from shifting the bowl's center.
            .frame(width: width, height: width)
        }
        .accessibilityHidden(true).allowsHitTesting(false)
    }
}

struct YashiGrain: View {
    let radius: CGFloat
    var body: some View {
        let edge = RoundedRectangle(cornerRadius: radius, style: .continuous)
        Image(uiImage: YashiCraft.grain).resizable()
            .saturation(0.86)
            .colorMultiply(Color(red: 1, green: 0.945, blue: 0.90))
            .overlay {
                LinearGradient(colors: [.white.opacity(0.22), .clear, Color.brown.opacity(0.13)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
            }
            .clipShape(edge)
            .overlay {
                edge.strokeBorder(LinearGradient(colors: [.white.opacity(0.82), .clear, .brown.opacity(0.68)],
                                                 startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 3)
            }
    }
}

struct YashiContactShadows: View {
    let pieces: [YashiPiece]
    var body: some View {
        Canvas { context, _ in
            for piece in pieces {
                let w = piece.size.width
                let h = piece.size.height
                let box = CGRect(x: piece.center.x - w * 0.40, y: piece.center.y - h * 0.37,
                                 width: w * 0.92, height: h * 0.90)
                if case .tile = piece.kind {
                    context.drawLayer { layer in
                        layer.addFilter(.blur(radius: h * 0.079))
                        let rect = CGRect(x: piece.center.x - w * 0.44, y: piece.center.y - h * 0.34,
                                          width: w * 0.92, height: h * 0.87)
                        layer.fill(Path(roundedRect: rect, cornerRadius: h * 0.11), with: .color(.black.opacity(0.46)))
                    }
                    continue
                }
                let shadow = Gradient(stops: [.init(color: .black.opacity(0.67), location: 0),
                                              .init(color: .black.opacity(0.32), location: 0.54),
                                              .init(color: .clear, location: 1)])
                context.fill(Path(ellipseIn: box.insetBy(dx: -0.16 * w, dy: -0.16 * h)),
                             with: .radialGradient(shadow, center: CGPoint(x: box.midX, y: box.midY),
                                                   startRadius: 0, endRadius: w * 0.61))
            }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// The tabletop origin is its top face. All sizes in this model are relative
/// to the side of a Go board. Furniture and input share one parent transform.
@MainActor final class YashiDeskModel: Entity {
    // A broad band of sunlight and the shadows of the eaves fall on the
    // wood. Keep the mask local to the desk when the viewer moves a window.
    private static let sunlight: TextureResource? = {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: .init(width: 1536, height: 768), format: format).image { image in
            let c = image.cgContext
            let space = CGColorSpaceCreateDeviceRGB()
            let dark = UIColor(red: 0.17, green: 0.08, blue: 0.03, alpha: 0.27)
            let bright = UIColor(red: 1, green: 0.84, blue: 0.60, alpha: 0.30)
            let glow = bright.withAlphaComponent(0.16)
            let mid = bright.withAlphaComponent(0.065)
            let bands = [mid, glow, bright, mid, dark, glow, mid, glow, bright, glow, mid]
            if let rays = CGGradient(colorsSpace: space, colors: bands.map(\.cgColor) as CFArray,
                                     locations: [0, 0.13, 0.19, 0.28, 0.33, 0.41, 0.58, 0.70, 0.77, 0.85, 1]) {
                c.drawLinearGradient(rays, start: .init(x: 96,y: -150), end: .init(x: 1410,y: 850), options: [.drawsBeforeStartLocation,.drawsAfterEndLocation])
            }
        }
        guard let cg = image.cgImage else { return nil }
        return try? TextureResource(image: cg, options: .init(semantic: .color))
    }()

    private static let lightMesh = MeshResource.generatePlane(width: 0.975, height: 0.96, cornerRadius: 0.024)
    private static let legMesh = MeshResource.generateBox(size: [0.065,0.097,0.15], cornerRadius: 0.017)
    private static let ringMesh = MeshResource.generateBox(size: [0.066,0.099,0.008], cornerRadius: 0.003)
    private let top = Entity()
    private let supports = Entity()
    let walnut: PhysicallyBasedMaterial
    private let brass = YashiCraft.finish(UIColor(red: 0.75, green: 0.54, blue: 0.25, alpha: 1), roughness: 0.37, metal: true)

    required init() {
        var oak = YashiCraft.finish(.init(white: 1, alpha: 1), roughness: 0.56)
        if let map = YashiCraft.walnutMap { oak.baseColor.texture = .init(map) }
        oak.specular = 0.15
        oak.clearcoat = 0.06
        walnut = oak
        super.init()
        addChild(top)
        addChild(supports)
        let brown = YashiCraft.finish(.init(red: 0.26, green: 0.135, blue: 0.075, alpha: 1), roughness: 0.44)
        let rails: [(Float, Float, Float, Float, PhysicallyBasedMaterial)] = [
            (1,1,0.060,0.0,walnut),
            (0.992,0.988,0.010,-0.060,brass),
            (0.995,0.990,0.020,-0.070,brown),
            (0.973,0.954,0.056,-0.090,walnut)
        ]
        for (w,d,h,z,material) in rails {
            let lip = ModelEntity(mesh: .generateBox(size: [w,d,h], cornerRadius: min(0.021,h * 0.45)),
                                  materials: [material])
            lip.position.z = z - h / 2
            top.addChild(lip)
        }
        if let sun = Self.sunlight {
            var lit = UnlitMaterial(applyPostProcessToneMap: false)
            lit.color = .init(tint: .white, texture: .init(sun))
            lit.blending = .transparent(opacity: 0.30)
            let patch = ModelEntity(mesh: Self.lightMesh, materials: [lit])
            patch.position.z = 0.0008
            top.addChild(patch)
        }
        for x: Float in [-0.435,0.435] {
            for y: Float in [-0.405,0.405] {
                let leg = ModelEntity(mesh: Self.legMesh, materials: [walnut])
                leg.position = [x,y,-0.20]
                supports.addChild(leg)
                let trim = ModelEntity(mesh: Self.ringMesh, materials: [brass])
                trim.position = [x,y,-0.253]
                supports.addChild(trim)
            }
        }
    }

    func fit(width: Float, depth: Float, unit: Float) {
        scale = .init(repeating: unit)
        top.scale = [width,depth,1]
        supports.scale = top.scale
    }
}

struct YashiDesk: View {
    let unit: CGFloat
    let width, depth: CGFloat
    let mount: YashiMount
    @Environment(\.physicalMetrics) private var metrics

    var body: some View {
        RealityView { content in
            content.add(YashiDeskModel())
            content.add(YashiCraft.windowLight())
        } update: { content in
            guard unit > 0, let desk = content.entities.compactMap({ $0 as? YashiDeskModel }).first else { return }
            mount.window = desk
            desk.fit(width: Float(width / unit), depth: Float(depth / unit),
                     unit: Float(metrics.convert(unit, to: .meters)))
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// A turned pedestal with a ball joint at the board pivot. The central
/// mount clears the bottom of the board through every tilt and bearing.
struct YashiStand: View {
    let height: CGFloat
    @Environment(\.physicalMetrics) private var metrics

    var body: some View {
        RealityView { content in
            let timber = YashiCraft.finish(UIColor(red: 0.31, green: 0.15, blue: 0.075, alpha: 1), roughness: 0.45)
            let brass = YashiCraft.finish(UIColor(red: 0.82, green: 0.58, blue: 0.27, alpha: 1),
                                          roughness: 0.36, metal: true)
            let post = YashiCraft.turned([(0,0), (0.43,0), (0.44,0.04), (0.40,0.085), (0.28,0.11),
                                         (0.18,0.16), (0.13,0.28), (0.11,0.64), (0.086,0.82), (0,0.91)], sides: 36)
            let stand = ModelEntity(mesh: post, materials: [timber])
            let joint = ModelEntity(mesh: .generateSphere(radius: 0.105), materials: [brass])
            joint.position.z = 0.91
            stand.addChild(joint)
            content.add(stand)
        } update: { content in
            content.entities.first?.scale = .init(repeating: Float(metrics.convert(height, to: .meters)))
        }
        .accessibilityHidden(true)
    }
}
