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
        let root = ModelEntity(mesh: vessel, materials: [walnut])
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
    static func pebbles(black: Bool, stones: [Transform]) -> Entity {
        let model = pebble(black: black)
        do {
            let data = try LowLevelInstanceData(instanceCount: stones.count)
            data.withMutableTransforms { matrices in
                for i in stones.indices { matrices[i] = stones[i].matrix }
            }
            model.components.set(try MeshInstancesComponent(mesh: stone, instances: data))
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
    @Environment(\.physicalMetrics) private var metrics

    var body: some View {
        GeometryReader { frame in
            let width = frame.size.width
            ZStack {
                Ellipse().fill(.black.opacity(0.68)).blur(radius: width * 0.075)
                    .frame(width: width, height: width * 0.94)
                    .offset(x: width * 0.066, y: width * 0.085)
                RealityView { content in
                    content.add(YashiCraft.bowl(black: black))
                    content.add(YashiCraft.windowLight())
                } update: { content in
                    let scale = Float(metrics.convert(width, to: .meters))
                    content.entities.first(where: { $0 is ModelEntity })?.scale = .init(repeating: scale)
                }
                .offset(z: width * 0.012)
            }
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

struct YashiEdge: View {
    var body: some View {
        GeometryReader { proxy in
            let side = proxy.size.height
            let depth = side * 0.044
            let radius = side * 0.036
            let tone = [Color(red: 0.24, green: 0.12, blue: 0.06),
                        Color(red: 0.54, green: 0.30, blue: 0.15),
                        Color(red: 0.30, green: 0.15, blue: 0.065)]
            ZStack {
                ForEach([-1.0, 1.0], id: \.self) { sign in
                    Capsule().fill(LinearGradient(colors: tone, startPoint: .leading, endPoint: .trailing))
                        .frame(width: depth * 1.56, height: depth)
                        .offset(x: proxy.size.width * 0.405 * sign, y: side / 2 + depth * 0.82)
                }
                RoundedRectangle(cornerRadius: radius)
                    .fill(LinearGradient(colors: tone, startPoint: .leading, endPoint: .trailing))
                    .offset(y: depth)
                RoundedRectangle(cornerRadius: radius)
                    .fill(Color(red: 0.44, green: 0.22, blue: 0.092)).offset(y: depth * 0.56)
                RoundedRectangle(cornerRadius: radius)
                    .fill(LinearGradient(colors: [Color(red: 0.55, green: 0.30, blue: 0.14),
                                                  Color(red: 0.76, green: 0.46, blue: 0.21),
                                                  Color(red: 0.47, green: 0.24, blue: 0.10)],
                                         startPoint: .leading, endPoint: .trailing))
                    .offset(y: depth * 0.46)
            }.padding(.horizontal, side * 0.019).shadow(color: .black.opacity(0.32), radius: depth * 0.42, y: depth * 0.20)
        }.accessibilityHidden(true).allowsHitTesting(false)
    }
}

/// A portable tray belongs to the movable board. The room desk remains
/// anchored in world space when a viewer rearranges or resizes the window.
struct YashiTray: View {
    var body: some View {
        GeometryReader { proxy in
            let d = proxy.size.height
            let edge = RoundedRectangle(cornerRadius: d * 0.049, style: .continuous)
            ZStack {
                edge.fill(Color(red: 0.17, green: 0.075, blue: 0.047))
                    .offset(y: d * 0.009)
                Image(uiImage: YashiCraft.walnut).resizable()
                    .saturation(0.78)
                    .overlay {
                        LinearGradient(colors: [.white.opacity(0.15), .clear, .black.opacity(0.32)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing)
                    }
                    .clipShape(edge)
                edge.strokeBorder(.black.opacity(0.42), lineWidth: d * 0.014)
                edge.inset(by: d * 0.014).strokeBorder(Color(red: 0.85, green: 0.66, blue: 0.40), lineWidth: 1.4)
                RoundedRectangle(cornerRadius: d * 0.032)
                    .fill(.black.opacity(0.64)).frame(width: d * 0.91, height: d * 0.91)
                    .blur(radius: d * 0.031).offset(x: d * 0.013, y: d * 0.024)
            }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}
