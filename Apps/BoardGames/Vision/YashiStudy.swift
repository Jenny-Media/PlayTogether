import RealityKit
import SwiftUI

@MainActor @Observable final class YashiStudy {
    static let spaceID = "board-games.yashi"
    var visible = false
    var transitioning = false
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

/// A hand-painted landscape on rice paper. The same artwork is used for
/// the folding screen in the immersive space and the window's header.
struct YashiLandscape: View {
    var body: some View {
        Canvas { context, size in
            let w = size.width, h = size.height
            guard w > 0, h > 0 else { return }
            let paper = Path(CGRect(origin: .zero, size: size))
            context.fill(paper, with: .linearGradient(
                Gradient(colors: [Color(red: 0.69, green: 0.49, blue: 0.32), Color(red: 1, green: 0.87, blue: 0.63)]),
                startPoint: .zero, endPoint: CGPoint(x: 0, y: h)))
            let r = h * 0.105
            context.fill(Path(ellipseIn: CGRect(x: w * 0.74 - r, y: h * 0.18, width: 2 * r, height: 2 * r)),
                         with: .color(Color(red: 0.78, green: 0.28, blue: 0.16).opacity(0.86)))
            for layer in 0..<6 {
                let k = CGFloat(layer)
                var ridge = Path()
                ridge.move(to: CGPoint(x: 0, y: h))
                for i in 0...680 {
                    let x = CGFloat(i) / 680
                    let u = x * (16 + k * 2) + k * 4.1
                    let noise = sin(u) + 0.52 * sin(u * 2.5) + 0.26 * sin(u * 5.7) + 0.05 * sin(u * 19)
                    let y = 0.38 + k * 0.095 - noise * 0.08 + sin(x * .pi) * 0.10
                    ridge.addLine(to: CGPoint(x: x * w, y: y * h))
                }
                ridge.addLine(to: CGPoint(x: w, y: h))
                ridge.closeSubpath()
                let ink = Color(red: 0.09, green: 0.19, blue: 0.17)
                context.fill(ridge, with: .linearGradient(Gradient(colors: [
                    ink.opacity(0.27 + Double(k) * 0.12), ink.opacity(0.03 + Double(k) * 0.08)
                ]), startPoint: CGPoint(x: 0, y: h * (0.30 + k * 0.095)), endPoint: CGPoint(x: 0, y: h)))
            }
            for i in 0..<12 {
                let x = w * (0.12 + CGFloat(i) * 0.025)
                let y = h * (0.27 - CGFloat(i) * 0.01 + 0.03 * sin(CGFloat(i) * 2.1))
                var bird = Path()
                bird.move(to: CGPoint(x: x - w * 0.005, y: y))
                bird.addLine(to: CGPoint(x: x, y: y + h * 0.009))
                bird.addLine(to: CGPoint(x: x + w * 0.006, y: y - h * 0.002))
                context.stroke(bird, with: .color(.black.opacity(0.5)), lineWidth: h / 470)
            }
        }
    }
}

/// This scene is decorative. The single app window retains the session,
/// local preferences and purchases when the user exits immersion.
struct YashiInterior: View {
    @Environment(YashiStudy.self) private var study

    var body: some View {
        RealityView { content in
            let room = Entity()
            let wood = SimpleMaterial(color: UIColor(red: 0.32, green: 0.15, blue: 0.075, alpha: 1),
                                      roughness: 0.48, isMetallic: false)
            let gold = SimpleMaterial(color: .init(red: 0.86, green: 0.54, blue: 0.23, alpha: 1),
                                      roughness: 0.34, isMetallic: true)
            let glow = UnlitMaterial(color: .init(red: 1, green: 0.67, blue: 0.29, alpha: 1))
            let mesh = MeshResource.generateBox(size: 1)
            @MainActor func beam(_ size: SIMD3<Float>, _ p: SIMD3<Float>, _ parent: Entity, gilt: Bool = false) {
                let bar = ModelEntity(mesh: mesh, materials: [gilt ? gold : wood])
                bar.scale = size
                bar.position = p
                parent.addChild(bar)
            }
            let screen = YashiLandscape().frame(width: 2048, height: 1024)
            let renderer = ImageRenderer(content: screen)
            if let image = renderer.cgImage,
               let texture = try? await TextureResource(image: image, options: .init(semantic: .color)) {
                var paper = UnlitMaterial()
                paper.color = .init(tint: .white, texture: .init(texture))
                let scroll = ModelEntity(mesh: .generatePlane(width: 6.4, height: 3.2), materials: [paper])
                scroll.position = [0, 1.55, -3.6]
                room.addChild(scroll)
            }
            for y: Float in [0.08, 0.42, 2.83, 3.03] {
                beam([6.55, 0.085, 0.10], [0, y, -3.52], room)
                beam([6.55, 0.009, 0.11], [0, y + 0.021, -3.515], room, gilt: true)
            }
            for sign: Float in [-1, 1] {
                for x: Float in [1.89, 2.88, 3.17] {
                    beam([0.12, 3.22, 0.16], [sign * x, 1.59, -3.47], room)
                }
                let wing = Entity()
                wing.position = [sign * 2.67, 1.56, -2.22]
                wing.orientation = simd_quatf(angle: -sign * 1.04, axis: [0, 1, 0])
                room.addChild(wing)
                for i in -6...6 {
                    beam([0.032, 3.04, 0.038], [Float(i) * 0.21, 0, 0], wing)
                    beam([2.58, 0.029, 0.038], [0, Float(i) * 0.25, 0], wing)
                }
                for x: Float in [-1.32, 1.32] { beam([0.12, 3.2, 0.13], [x, 0, 0], wing) }
                let lantern = Entity()
                lantern.position = [sign * 1.68, 2.03, -2.54]
                room.addChild(lantern)
                let lamp = ModelEntity(mesh: .generateSphere(radius: 0.19), materials: [glow])
                lamp.scale = [1, 1.33, 1]
                lantern.addChild(lamp)
                for i in -5...5 {
                    let y = Float(i) * 0.04
                    let radius = sqrt(1 - y * y / 0.064) * 0.193
                    let hoop = ModelEntity(mesh: .generateCylinder(height: 0.006, radius: radius), materials: [wood])
                    hoop.position.y = y
                    lantern.addChild(hoop)
                }
                for signY: Float in [-1, 1] {
                    beam([0.18, 0.055, 0.18], [0, signY * 0.239, 0], lantern, gilt: true)
                }
                beam([0.011, 0.92, 0.011], [0, 0.70, 0], lantern)
                beam([0.025, 0.18, 0.025], [0, -0.34, 0], lantern, gilt: true)
            }
            content.add(room)
        }
        .onAppear { study.visible = true }
        .onDisappear { study.visible = false }
    }
}
