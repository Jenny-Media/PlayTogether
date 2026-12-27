import RealityKit
import SwiftUI

@MainActor @Observable final class YashiStudy {
    static let spaceID = "board-games.yashi"
    var visible = false
    var transitioning = false
    var isolatedPassthrough = false
    var shouldClose: Bool { windows.isEmpty && (visible || isolatedPassthrough) }
    var windows = Set<UUID>()
    private var light: EnvironmentResource?
    func daylight() async -> EnvironmentResource? {
        if let light { return light }
        guard let cgImage = YashiCraft.image("Stillwater")?.cgImage else { return nil }
        let lighting = try? await EnvironmentResource(equirectangular: cgImage, withName: "Morning")
        light = lighting
        return lighting
    }
}

struct YashiWindowLifecycle: ViewModifier {
    @Environment(YashiStudy.self) private var study
    @Environment(\.dismissImmersiveSpace) private var dismiss
    @State private var id = UUID()

    func body(content: Content) -> some View {
        content
            .onAppear { study.windows.insert(id) }
            .onDisappear {
                study.windows.remove(id)
                if study.shouldClose {
                    Task { @MainActor in
                        if study.shouldClose { await dismiss() }
                    }
                }
            }
    }
}

// Also check from inside the space. The last window can close while the
// system is still presenting it, before its first appearance callback.
struct YashiSpaceLifecycle: ViewModifier {
    @Environment(YashiStudy.self) private var study
    @Environment(\.dismissImmersiveSpace) private var dismiss
    var passthrough = false

    func body(content: Content) -> some View {
        content
            .onAppear {
                if passthrough { study.isolatedPassthrough = true }
                else { study.visible = true }
                Task { @MainActor in
                    if study.shouldClose { await dismiss() }
                }
            }
            .onDisappear {
                if passthrough { study.isolatedPassthrough = false }
                else { study.visible = false }
            }
    }
}

struct YashiEnvironmentButton: View {
    @Environment(YashiStudy.self) private var study
    @Environment(\.openImmersiveSpace) private var open
    @Environment(\.dismissImmersiveSpace) private var dismiss
    @State private var failed = false

    var body: some View {
        Button {
            guard !study.transitioning else { return }
            study.transitioning = true
            Task { @MainActor in
                defer { study.transitioning = false }
                if study.visible {
                    await dismiss()
                } else {
                    switch await open(id: YashiStudy.spaceID) {
                    case .opened, .userCancelled: break
                    default: failed = true
                    }
                }
            }
        } label: {
            Label {
                if study.visible { Text("退出雅室", tableName: "Yashi") }
                else { Text("雅室", tableName: "Yashi") }
            } icon: { Image(systemName: study.visible ? "visionpro" : "mountain.2") }
        }
        .disabled(study.transitioning)
        .accessibilityIdentifier("yashi-environment")
        .alert(Text("无法打开雅室", tableName: "Yashi"), isPresented: $failed) { Button("关闭") {} }
    }
}

/// The board and the session stay in the app window while this space opens and closes.
/// Only the distant light field is baked. Near surfaces get their own geometry.
struct YashiInterior: View {
    @Environment(YashiStudy.self) private var study
    @Environment(\.dismissImmersiveSpace) private var dismiss

    var body: some View {
        RealityView { content in
            do {
                let panorama = try await TextureResource(named: "Stillwater.png")
                var painted = UnlitMaterial(applyPostProcessToneMap: false)
                painted.color = .init(tint: .white, texture: .init(panorama))
                painted.faceCulling = .none
                let landscape = ModelEntity(mesh: Self.surround(), materials: [painted])
                landscape.position.y = 1.36
                content.add(landscape)
                if let daylight = await study.daylight() {
                    let probe = VirtualEnvironmentProbeComponent.Probe(environment: daylight, intensityExponent: 1.85)
                    landscape.components.set(VirtualEnvironmentProbeComponent(source: .single(probe)))
                }

                var walnut = YashiCraft.finish(.init(white: 0.94, alpha: 1), roughness: 0.72)
                walnut.specular = 0.075
                walnut.clearcoat = 0.0
                if let map = YashiCraft.walnutMap { walnut.baseColor.texture = .init(map) }
                let table = ModelEntity(mesh: .generateBox(size: [5.8,0.078,2.95], cornerRadius: 0.024),
                                        materials: [walnut])
                table.position = [0, 0.83, -1.95]
                content.add(table)
                content.add(Self.veranda(wood: walnut))
            } catch {
                await dismiss()
            }
        }
        .modifier(YashiSpaceLifecycle())
    }

    @MainActor private static func veranda(wood: PhysicallyBasedMaterial) -> Entity {
        let veranda = Entity()
        let bronze = YashiCraft.finish(.init(red: 0.65, green: 0.47, blue: 0.26, alpha: 1), roughness: 0.42, metal: true)
        func block(_ size: SIMD3<Float>, _ position: SIMD3<Float>, _ finish: PhysicallyBasedMaterial,
                   radius: Float = 0.005) {
            let beam = ModelEntity(mesh: .generateBox(size: size, cornerRadius: radius), materials: [finish])
            beam.position = position
            veranda.addChild(beam)
        }
        // Place a single open bay around the view, leaving the center unobstructed.
        block([0.24,4.4,0.24], [-2.76,2.0,-3.48], wood, radius: 0.022)
        block([0.251,0.018,0.25], [-2.76,1.04,-3.48], bronze)
        block([0.28,0.080,0.30], [-2.76,0.99,-3.48], wood)
        block([1.38,0.098,0.22], [-3.39,1.09,-3.48], wood)
        for x: Float in [-2.23,2.23] {
            block([0.12,0.82,0.12],[x,0.41,-3.18],wood)
            block([0.12,0.82,0.12],[x,0.41,-0.71],wood)
        }
        // A low-contrast projected wash above the wood, with sunlight
        // broken up by the rafters. The desk and cup share the same anchor.
        if let light = Self.daylightPatch {
            var material = UnlitMaterial(applyPostProcessToneMap: false)
            material.color = .init(tint: .white, texture: .init(light))
            material.blending = .transparent(opacity: 1.0)
            let wash = ModelEntity(mesh: .generatePlane(width: 5.79, depth: 2.94), materials: [material])
            wash.position = [0,0.8696,-1.95]
            veranda.addChild(wash)
        }
        let cup = Entity()
        var lacquer = wood
        lacquer.baseColor.tint = UIColor(white: 0.47, alpha: 1)
        let glaze = YashiCraft.finish(.init(red: 0.49, green: 0.64, blue: 0.54, alpha: 1), roughness: 0.24)
        var tea = YashiCraft.finish(.init(red: 0.53, green: 0.29, blue: 0.074, alpha: 1), roughness: 0.52)
        tea.clearcoat = 0.0
        tea.specular = 0.05
        for (mesh, finish) in [
            (YashiCraft.turned([(0,0),(0.076,0),(0.082,0.010),(0.080,0.014),(0.036,0.011),(0,0.011)], sides: 48), lacquer),
            (YashiCraft.turned([(0,0.011),(0.032,0.011),(0.033,0.020),(0.044,0.026),(0.058,0.046),
                                (0.064,0.083),(0.060,0.085),(0.053,0.051),(0.036,0.028),(0,0.027)], sides: 64), glaze),
            (YashiCraft.turned([(0.061,0.075),(0.059,0.074),(0,0.074)], sides: 48), tea)
        ] {
            cup.addChild(ModelEntity(mesh: mesh, materials: [finish]))
        }
        cup.position = [1.21,0.870,-2.04]
        cup.orientation = simd_quatf(angle: -.pi / 2, axis: [1,0,0])
        cup.scale = .init(repeating: 1.32)
        veranda.addChild(cup)
        for model in cup.children {
            model.components.set(GroundingShadowComponent(castsShadow: true))
        }
        return veranda
    }

    @MainActor private static let daylightPatch: TextureResource? = {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let light = UIGraphicsImageRenderer(size: .init(width: 1536, height: 768), format: format).image { image in
            let c = image.cgContext
            let colorSpace = CGColorSpaceCreateDeviceRGB()
            let shade = UIColor(red: 0.13, green: 0.05, blue: 0.022, alpha: 0.34)
            let sun = UIColor(red: 1, green: 0.79, blue: 0.52, alpha: 0.18)
            let clear = sun.withAlphaComponent(0.01)
            let hues = [shade, clear, sun, clear, sun, clear, shade, clear, sun, clear, shade]
            if let bands = CGGradient(colorsSpace: colorSpace, colors: hues.map(\.cgColor) as CFArray,
                                      locations: [0,0.15,0.19,0.255,0.295,0.385,0.49,0.705,0.765,0.84,1]) {
                c.drawLinearGradient(bands, start: .init(x: 35, y: 90), end: .init(x: 1460, y: 685),
                                     options: [.drawsBeforeStartLocation,.drawsAfterEndLocation])
            }
            let umbra = UIColor.black.withAlphaComponent(0.45)
            if let shadow = CGGradient(colorsSpace: colorSpace,
                                       colors: [umbra.cgColor, UIColor.clear.cgColor] as CFArray, locations: [0,1]) {
                let center = CGPoint(x: 1091, y: 360)
                c.drawRadialGradient(shadow, startCenter: center, startRadius: 25,
                                     endCenter: center, endRadius: 55, options: [.drawsBeforeStartLocation])
            }
        }
        guard let cg = light.cgImage else { return nil }
        return try? TextureResource(image: cg, options: .init(semantic: .color))
    }()

    /// More of the texture is devoted to the front vista. At the veranda the
    /// surface curves toward the viewer, while the mountains remain distant.
    private static func surround() -> MeshResource {
        var mesh = MeshDescriptor(name: "Stillwater")
        var vertices = [SIMD3<Float>]()
        var uvs = [SIMD2<Float>]()
        var triangles = [UInt32]()
        let cols = 144, rows = 72
        for row in 0...rows {
            let v = Float(row) / Float(rows)
            let latitude = (v - 0.5) * .pi
            let y = sin(latitude)
            for col in 0...cols {
                let u = Float(col) / Float(cols)
                let longitude = (u - 0.5) * .pi * 2
                let x = sin(longitude) * cos(latitude)
                let z = -cos(longitude) * cos(latitude)
                let d = min(30, 3 / max(0.05, 1 + z), 1.36 / max(0.01, -y), 2.7 / max(0.01,y))
                vertices.append([d * x,d * y,d * z])
                // Expand detail in the forward field without folding the back
                // of the panorama over itself. The endpoints stay at 0 and 1.
                let spread = sin(longitude) * 0.145 + sin(2 * longitude) * 0.020
                let s = u + spread - 0.019 * (1 + cos(longitude))
                uvs.append([s, v + sin(latitude * 2) * 0.056 - 0.043 * cos(latitude)])
                if row > 0 && col > 0 {
                    let k = UInt32(row * (cols + 1) + col), p = k - UInt32(cols + 1)
                    triangles += [p-1,p,k,p-1,k,k-1]
                }
            }
        }
        mesh.positions = .init(vertices)
        mesh.textureCoordinates = .init(uvs)
        mesh.primitives = .triangles(triangles)
        return YashiCraft.mesh(mesh)
    }
}
