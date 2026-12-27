import RealityKit
import SwiftUI

@MainActor @Observable final class YashiStudy {
    static let spaceID = "board-games.yashi"
    var visible = false
    var transitioning = false
    var isolatedPassthrough = false
    var shouldClose: Bool { windows.isEmpty && (visible || isolatedPassthrough) }
    var windows = Set<UUID>()
    // The near desk belongs to the playable window when a match is on it.
    var gameTables = [UUID:YashiMount]()
    @ObservationIgnored weak var furnishings: YashiFurnishings?
    func leaveStudy() {
        visible = false
        furnishings?.stop()
        furnishings = nil
        // The immersive scene may already have released its furniture.
        for mount in gameTables.values { mount.window?.isEnabled = true }
    }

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
                else { study.leaveStudy() }
            }
    }
}

struct YashiEnvironmentButton: View {
    @Environment(YashiStudy.self) private var study
    @Environment(\.openImmersiveSpace) private var open
    @Environment(\.dismissImmersiveSpace) private var dismiss
    @State private var failed = false

    var segmented = false

    private func toggle() {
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
    }

    var body: some View {
        Group {
            if segmented {
                HStack(spacing: 2) {
                    segment(false)
                    segment(true)
                }
            } else {
                Button(action: toggle) {
                    Label {
                        if study.visible { Text("退出雅室", tableName: "Yashi") }
                        else { Text("雅室", tableName: "Yashi") }
                    } icon: { Image(systemName: study.visible ? "visionpro" : "mountain.2") }
                }
                .accessibilityIdentifier("yashi-environment")
            }
        }
        .disabled(study.transitioning)
        .alert(Text("无法打开雅室", tableName: "Yashi"), isPresented: $failed) { Button("关闭") {} }
    }
    private func segment(_ immersive: Bool) -> some View {
        let active = study.visible == immersive
        return Button { if !active { toggle() } } label: {
            HStack(spacing: 8) {
                Image(systemName: immersive ? "mountain.2" : "visionpro")
                if immersive { Text("雅室", tableName: "Yashi") }
                else { Text("透视", tableName: "Yashi") }
            }
            .font(.headline)
            .padding(.horizontal, 16)
            .frame(minHeight: 54)
            .background(.white.opacity(active ? 0.25 : 0), in: Capsule())
            .overlay { Capsule().strokeBorder(.white.opacity(active ? 0.7 : 0)) }
            .contentShape(.interaction, Capsule())
            .hoverEffect()
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(active ? .isSelected : [])
        .accessibilityLabel(immersive ? Text("雅室", tableName: "Yashi") : Text("透视", tableName: "Yashi"))
        .accessibilityHint(!immersive && !active ? Text("退出雅室", tableName: "Yashi") : Text(verbatim: ""))
        .accessibilityIdentifier(active ? "yashi-active-environment" : "yashi-environment")
    }

}

/// A reference to the rendered desk, never to a board, player, or match.
/// While entering the study the window desk stays visible until conversion succeeds.
@MainActor final class YashiMount {
    weak var window: YashiDeskModel?
    let studio: Bool

    init(studio: Bool = false) { self.studio = studio }
}

/// Windows have finite bounds. In the study we can extend the same desk
/// beyond the window. A second table keeps its own smaller support.
@MainActor final class YashiFurnishings: Entity {
    var observation: EventSubscription?
    private weak var source: YashiDeskModel?
    private var lastPose: simd_float4x4?
    private let extended = YashiDeskModel()
    private lazy var cup = YashiInterior.cup(wood: extended.walnut)

    required init() {
        super.init()
        extended.fit(width: 4.95, depth: 1.84, unit: 1)
        extended.position.y = -0.33
        addChild(extended)
        cup.position = [1.029,0.044,0.001]
        cup.scale = .init(repeating: 1.21)
        addChild(cup)
        isEnabled = false
    }

    func update(_ mounts: [UUID:YashiMount]) {
        guard mounts.count == 1, let mount = mounts.values.first, let window = mount.window, window.scene != nil,
              let pose = window.transformMatrix(relativeTo: .immersiveSpace) else {
            detach()
            return
        }
        if source !== window {
            detach()
            cup.position.x = mount.studio ? 1.56 : 1.029
            source = window
            window.isEnabled = false
        }
        if lastPose != pose {
            setTransformMatrix(pose, relativeTo: nil)
            lastPose = pose
        }
        if !isEnabled { isEnabled = true }
    }

    private func detach() {
        source?.isEnabled = true
        source = nil
        lastPose = nil
        if isEnabled { isEnabled = false }
    }

    func stop() {
        observation?.cancel()
        observation = nil
        detach()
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
                guard !Task.isCancelled else { return }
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

                guard !Task.isCancelled else { return }
                var walnut = YashiCraft.finish(.init(white: 0.94, alpha: 1), roughness: 0.72)
                walnut.specular = 0.075
                walnut.clearcoat = 0.0
                if let map = YashiCraft.walnutMap { walnut.baseColor.texture = .init(map) }
                let table = ModelEntity(mesh: .generateBox(size: [5.8,0.078,2.95], cornerRadius: 0.024),
                                        materials: [walnut])
                table.position = [0, 0.83, -1.95]
                let furniture = Entity()
                furniture.name = "study-desk"
                furniture.addChild(table)
                content.add(furniture)
                let near = YashiFurnishings()
                content.add(near)
                study.furnishings?.stop()
                study.furnishings = near
                let host = study
                near.observation = content.subscribe(to: SceneEvents.Update.self) { [weak near, weak host] _ in
                    guard let host, host.visible, let near, host.furnishings === near else { return }
                    near.update(host.gameTables)
                }
                content.add(Self.veranda(wood: walnut, furniture: furniture))
            } catch {
                if !Task.isCancelled { await dismiss() }
            }
        } update: { content in
            content.entities.first(where: { $0.name == "study-desk" })?.isEnabled = study.gameTables.isEmpty
        }
        .modifier(YashiSpaceLifecycle())
    }

    @MainActor private static func veranda(wood: PhysicallyBasedMaterial, furniture: Entity) -> Entity {
        let veranda = Entity()
        let bronze = YashiCraft.finish(.init(red: 0.65, green: 0.47, blue: 0.26, alpha: 1), roughness: 0.42, metal: true)
        func block(_ size: SIMD3<Float>, _ position: SIMD3<Float>, _ finish: PhysicallyBasedMaterial,
                   radius: Float = 0.005, on desk: Bool = false) {
            let beam = ModelEntity(mesh: .generateBox(size: size, cornerRadius: radius), materials: [finish])
            beam.position = position
            (desk ? furniture : veranda).addChild(beam)
        }
        // Place a single open bay around the view, leaving the center unobstructed.
        block([0.24,12,0.24], [-2.76,-1.8,-3.48], wood, radius: 0.022)
        block([0.251,0.018,0.25], [-2.76,1.04,-3.48], bronze)
        block([0.28,0.080,0.30], [-2.76,0.99,-3.48], wood)
        block([1.38,0.098,0.22], [-3.39,1.09,-3.48], wood)
        for x: Float in [-2.23,2.23] {
            block([0.12,0.82,0.12],[x,0.41,-3.18],wood, on: true)
            block([0.12,0.82,0.12],[x,0.41,-0.71],wood, on: true)
        }
        // A low-contrast projected wash above the wood, with sunlight
        // broken up by the rafters. The desk and cup share the same anchor.
        if let light = Self.daylightPatch {
            var material = UnlitMaterial(applyPostProcessToneMap: false)
            material.color = .init(tint: .white, texture: .init(light))
            material.blending = .transparent(opacity: 1.0)
            let wash = ModelEntity(mesh: .generatePlane(width: 5.79, depth: 2.94), materials: [material])
            wash.position = [0,0.8696,-1.95]
            furniture.addChild(wash)
        }
        let cup = Self.cup(wood: wood)
        cup.position = [1.21,0.870,-2.04]
        cup.orientation = simd_quatf(angle: -.pi / 2, axis: [1,0,0])
        cup.scale = .init(repeating: 1.32)
        furniture.addChild(cup)
        return veranda
    }

    @MainActor static func cup(wood: PhysicallyBasedMaterial) -> Entity {
        let cup = Entity()
        var lacquer = wood
        lacquer.baseColor.tint = UIColor(white: 0.47, alpha: 1)
        let glaze = YashiCraft.finish(.init(red: 0.49, green: 0.64, blue: 0.54, alpha: 1), roughness: 0.24)
        var tea = YashiCraft.finish(.init(red: 0.42, green: 0.22, blue: 0.06, alpha: 1), roughness: 0.14)
        tea.clearcoat = 0.72
        tea.specular = 0.68
        for (mesh, finish) in [
            (YashiCraft.turned([(0,0),(0.076,0),(0.082,0.010),(0.080,0.014),(0.036,0.011),(0,0.011)], sides: 48), lacquer),
            (YashiCraft.turned([(0,0.011),(0.028,0.011),(0.029,0.020),(0.040,0.024),(0.050,0.032),
                                (0.057,0.043),(0.060,0.054),(0.062,0.069),(0.065,0.076),(0.064,0.078),
                                (0.061,0.077),(0.058,0.071),(0.053,0.045),(0.036,0.028),(0,0.027)], sides: 64), glaze),
            (YashiCraft.turned([(0.058,0.061),(0.054,0.058),(0.050,0.057),(0,0.057)], sides: 48), tea)
        ] {
            cup.addChild(ModelEntity(mesh: mesh, materials: [finish]))
        }
        for model in cup.children {
            model.components.set(GroundingShadowComponent(castsShadow: true))
        }
        return cup
    }

    @MainActor private static let daylightPatch: TextureResource? = {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let light = UIGraphicsImageRenderer(size: .init(width: 1536, height: 768), format: format).image { image in
            let c = image.cgContext
            let colorSpace = CGColorSpaceCreateDeviceRGB()
            let shade = UIColor(red: 0.13, green: 0.05, blue: 0.022, alpha: 0.19)
            let sun = UIColor(red: 1, green: 0.79, blue: 0.52, alpha: 0.10)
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
                // Ease the vertical framing away from the central bay so
                // that the distant waterline stays level across a wide view.
                let horizon = 0.044 + 0.114 * max(0, cos(longitude))
                uvs.append([s, v + sin(latitude * 2) * 0.056 - horizon * cos(latitude)])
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
