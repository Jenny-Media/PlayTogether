import ChessCore
import RealityKit
import SwiftUI

/// A display set, independent of live pieces and saved positions. Coordinates
/// are in case widths. The base rests on Z=0 and the hinge runs along X.
@MainActor final class YashiCase {
    let base = Entity()
    let hinge = Entity()
    let contents = Entity()
    let game: BoardTitle
    private let finish: PhysicallyBasedMaterial
    private let velvet: PhysicallyBasedMaterial
    private static let brass = YashiCraft.finish(
        UIColor(red: 0.96, green: 0.679, blue: 0.29, alpha: 1), roughness: 0.32, metal: true)
    private static let shadow = YashiCraft.finish(UIColor(white: 0.063, alpha: 1), roughness: 0.98)
    private static let ball = MeshResource.generateSphere(radius: 0.5)
    private static let pin = MeshResource.generateCylinder(height: 1, radius: 0.5)
    /// A matte, mottled fabric with contact darkening near all four rails.
    private static let nap: TextureResource? = {
        let w = 768
        let h = 384
        var pixels = [UInt8](repeating: 255, count: w * h * 4)
        var seed: UInt32 = 719
        for y in 0..<h {
            for x in 0..<w {
                seed = seed &* 1_664_525 &+ 1_013_904_223
                let weave = ((x + y) % 6 < 3 ? 6 : -6) + ((x - y + h) % 8 < 4 ? 5 : -5)
                let edge = min(x, w - 1 - x, y, h - 1 - y)
                let shade = min(165, edge * 4) + 39 + Int(seed >> 27) + weave
                let k = 4 * (y * w + x)
                for j in 0..<3 { pixels[k + j] = UInt8(shade) }
            }
        }
        guard let data = CGDataProvider(data: Data(pixels) as CFData),
            let image = CGImage(
                width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32,
                bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue),
                provider: data, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        else { return nil }
        return try? TextureResource(image: image, options: .init(semantic: .color))
    }()
    private static let shortEdge: Float = 0.53
    private static let wall: Float = 0.14
    private static let axis = SIMD3<Float>(1, 0, 0)

    init(_ game: BoardTitle, locale: Locale) {
        self.game = game
        let colors: (UIColor, UIColor) =
            switch game {
            case .go: (.white, UIColor(rgb: 0x582e1f))
            case .gomoku: (UIColor(rgb: 0xe6b482), UIColor(rgb: 0x643d25))
            case .star: (UIColor(rgb: 0x15504e), UIColor(rgb: 0x16403d))
            case .xiangqi: (UIColor(rgb: 0x8a190e), UIColor(rgb: 0x580e0b))
            case .chess: (UIColor(rgb: 0x272222), UIColor(rgb: 0x482d26))
            case .junqi: (UIColor(rgb: 0x46512b), UIColor(rgb: 0x353b1d))
            }
        var wood = YashiCraft.finish(colors.0, roughness: 0.42)
        if let map = game == .go ? YashiCraft.walnutMap : (game == .gomoku ? YashiCraft.wood : nil) {
            wood.baseColor.texture = .init(map)
        }
        wood.specular = 0.26
        finish = wood
        var felt = YashiCraft.finish(colors.1, roughness: 1)
        if let nap = Self.nap { felt.baseColor.texture = .init(nap) }
        felt.clearcoat = 0.0
        felt.specular = 0.05
        velvet = felt
        base.addChild(hinge)
        base.addChild(contents)
        buildBox(locale: locale)
        switch game {
        case .go: bowls()
        case .gomoku: stones()
        case .star: marbles()
        case .xiangqi: discs()
        case .chess: carvings()
        case .junqi: tiles()
        }
        setOpen(true, animated: false)
    }

    func setOpen(_ open: Bool, animated: Bool) {
        let rotation = simd_quatf(angle: open ? -1.78 : 0, axis: Self.axis)
        var pose = hinge.transform
        pose.rotation = rotation
        hinge.stopAllAnimations()
        if animated {
            hinge.move(
                to: pose, relativeTo: base, duration: open ? 0.26 : 0.15,
                timingFunction: open ? .easeOut : .easeIn)
        } else {
            hinge.transform = pose
        }
    }

    @discardableResult
    private func block(
        _ parent: Entity, _ size: SIMD3<Float>, _ center: SIMD3<Float>,
        _ material: PhysicallyBasedMaterial, _ radius: Float = 0.006
    ) -> ModelEntity {
        let model = ModelEntity(mesh: .generateBox(size: size, cornerRadius: radius), materials: [material])
        model.position = center
        parent.addChild(model)
        return model
    }

    private func pin(_ parent: Entity, _ center: SIMD3<Float>, _ size: SIMD3<Float>, vertical: Bool = false) {
        let model = ModelEntity(mesh: Self.pin, materials: [Self.brass])
        model.position = center
        model.scale = size
        model.orientation = simd_quatf(angle: .pi / 2, axis: vertical ? Self.axis : [0, 0, 1])
        parent.addChild(model)
    }

    private func buildBox(locale: Locale) {
        let d = Self.shortEdge
        let h = Self.wall
        let accent = YashiCraft.finish(UIColor(rgb: 0x5a2c16), roughness: 0.5)
        block(base, [1, d, 0.048], [0, 0, 0.024], finish, 0.021)
        // Raised felt cradles keep the pieces seated even when viewed from the side.
        let bed: Float =
            switch game {
            case .xiangqi: 0.10
            case .junqi: 0.072
            case .gomoku: 0.078
            default: 0.053
            }
        block(base, [0.969, d - 0.030, bed - 0.044], [0, 0, (bed + 0.044) / 2], velvet, 0.004)
        for sign: Float in [-1, 1] {
            block(base, [1, 0.043, h - 0.018], [0, sign * (d / 2 - 0.021), h / 2 + 0.009], finish, 0.013)
            block(base, [0.042, d - 0.057, h - 0.018], [sign * 0.479, 0, h / 2 + 0.009], finish, 0.010)
            block(base, [0.946, 0.004, 0.004], [0, sign * (d / 2 - 0.029), h], Self.brass, 0.001)
            block(base, [0.004, d - 0.058, 0.004], [sign * 0.472, 0, h], Self.brass, 0.001)
        }
        hinge.position = [0, d / 2, h + 0.001]
        block(hinge, [1, d, 0.038], [0, -d / 2, 0.141], finish, 0.016)
        block(hinge, [0.949, d - 0.051, 0.01], [0, -d / 2, 0.121], velvet, 0.004)
        for sign: Float in [-1, 1] {
            let y = -d / 2 + sign * (d / 2 - 0.021)
            block(hinge, [1, 0.042, 0.14], [0, y, 0.07], finish, 0.013)
            block(hinge, [0.042, d - 0.056, 0.14], [sign * 0.479, -d / 2, 0.07], finish, 0.011)
            block(hinge, [0.955, 0.004, 0.003], [0, y, 0], Self.brass, 0.001)
            block(hinge, [0.004, d - 0.045, 0.003], [sign * 0.477, -d / 2, 0], Self.brass, 0.001)
            if game != .go && game != .gomoku {
                let corner: Float = 0.462 * sign
                block(base, [0.073, 0.053, 0.009], [corner, -0.241, h], Self.brass, 0.004)
                block(base, [0.073, 0.01, 0.062], [corner, -0.265, h - 0.027], Self.brass, 0.004)
                pin(base, [corner, -0.272, h - 0.027], [0.018, 0.008, 0.018])
            }
            // Stepped trim and hinge leaves catch a thin line of daylight.
            block(hinge, [0.915, 0.012, 0.011], [0, y - sign * 0.026, 0.108], accent, 0.004)
            block(hinge, [0.009, d - 0.078, 0.011], [sign * 0.452, -d / 2, 0.108], accent, 0.003)
            block(base, [0.963, 0.005, 0.004], [0, sign * d / 2, 0.117], Self.brass, 0.001)
            let x = sign * (game == .chess ? 0.406 : 0.364)
            pin(base, [x, d / 2, h], [0.032, 0.096, 0.032])
            block(base, [0.085, 0.046, 0.008], [x, d / 2 - 0.022, h], Self.brass, 0.004)
            block(hinge, [0.085, 0.042, 0.01], [x, -0.023, 0.001], Self.brass, 0.003)
            for dx: Float in [-0.026, 0.026] {
                pin(base, [x + dx, d / 2 - 0.029, h + 0.004], [0.010, 0.005, 0.010], vertical: true)
            }
        }
        block(hinge, [0.163, 0.057, 0.064], [0, -d + 0.017, 0.024], Self.brass, 0.008)
        block(base, [0.144, 0.017, 0.052], [0, -d / 2, 0.075], Self.brass, 0.008)
        for s: Float in [-1, 1] {
            pin(hinge, [s * 0.055, -d + 0.018, -0.009], [0.016, 0.007, 0.016], vertical: true)
            let stud = ModelEntity(mesh: Self.ball, materials: [Self.brass])
            stud.scale = [0.07, 0.034, 0.07]
            stud.position = [s * 0.064, -d / 2, 0.075]
            base.addChild(stud)
        }
        let catchPlate = ModelEntity(mesh: Self.pin, materials: [Self.brass])
        catchPlate.position = [0, -d / 2 - 0.012, 0.076]
        catchPlate.scale = [0.091, 0.022, 0.091]
        base.addChild(catchPlate)
        let key = ModelEntity(mesh: Self.pin, materials: [Self.shadow])
        key.position = [0, -d / 2 - 0.024, 0.081]
        key.scale = [0.028, 0.004, 0.029]
        base.addChild(key)
        let label = HStack(spacing: 12) {
            Rectangle().frame(width: 70, height: 1)
            Rectangle().frame(width: 5, height: 5).rotationEffect(.degrees(45))
            Text(game.name).font(.system(size: 46, weight: .semibold, design: .serif)).lineLimit(1).minimumScaleFactor(
                0.6)
            Image(systemName: "chevron.right").font(.system(size: 22, weight: .medium))
            Rectangle().frame(width: 5, height: 5).rotationEffect(.degrees(45))
            Rectangle().frame(width: 70, height: 1)
        }.foregroundStyle(Color(red: 1, green: 0.84, blue: 0.53)).frame(width: 580, height: 76)
            .environment(\.locale, locale)
        imprint(label, on: hinge, size: [0.79, 0.104], at: [0, -d / 2, 0.114], inside: true)
    }

    private func imprint<V: View>(
        _ label: V, on entity: Entity, size: SIMD2<Float>,
        at center: SIMD3<Float>, inside: Bool = false
    ) {
        let painter = ImageRenderer(content: label)
        painter.scale = 2
        guard let image = painter.cgImage,
            let map = try? TextureResource(image: image, options: .init(semantic: .color))
        else { return }
        var ink = UnlitMaterial(applyPostProcessToneMap: false)
        ink.color = .init(tint: .white, texture: .init(map))
        ink.blending = .transparent(opacity: 1.0)
        let plate = ModelEntity(mesh: .generatePlane(width: size.x, height: size.y), materials: [ink])
        plate.position = center
        if inside { plate.orientation = simd_quatf(angle: .pi, axis: Self.axis) }
        entity.addChild(plate)
    }

    private func bowls() {
        for s: Float in [-1, 1] {
            let bowl = YashiCraft.bowl(black: s < 0)
            bowl.position = [s * 0.224, 0, 0.053]
            bowl.scale = [0.417, 0.417, 0.365]
            contents.addChild(bowl)
        }
    }

    private func stones() {
        block(contents, [0.918, 0.018, 0.077], [0, -0.076, 0.091], finish)
        block(contents, [0.017, 0.29, 0.077], [0, 0.076, 0.091], finish)
        block(base, [0.917, 0.134, 0.029], [0, -0.152, 0.091], velvet)
        for s: Float in [-1, 1] {
            var stones = [Transform]()
            for j in 0..<3 {
                for i in 0..<4 {
                    let x = s * (0.071 + Float(i) * 0.103) + Float(j % 2) * 0.012
                    let y = -0.013 + Float(j) * 0.088
                    let tilt = Float(i + 3 * j)
                    stones.append(
                        Transform(
                            scale: .init(repeating: 0.107),
                            rotation: .init(angle: 0.29 * sin(tilt), axis: [1, 0, 0]),
                            translation: [x, y, 0.078 + 0.004 * cos(tilt)]))
                }
            }
            if s < 0 {
                for i in -2...2 {
                    stones.append(
                        Transform(
                            scale: .init(repeating: 0.136),
                            rotation: .init(angle: 0, axis: Self.axis), translation: [Float(i) * 0.172, -0.151, 0.106]))
                }
            }
            contents.addChild(YashiCraft.pebbles(black: s < 0, stones: stones))
        }
    }

    private func marbles() {
        let dyes = [0x9534ca, 0xeb9611, 0x134bdb, 0x029c77, 0xd31820, 0x16cbe0]
        for (i, dye) in dyes.enumerated() {
            let x = Float(i % 3 - 1) * 0.301
            let y: Float = i < 3 ? 0.106 : -0.106
            var enamel = YashiCraft.finish(UIColor(rgb: dye), roughness: 0.12)
            enamel.clearcoat = 1.0
            enamel.clearcoatRoughness = 0.1
            for j in 0..<6 {
                let ball = ModelEntity(mesh: Self.ball, materials: [enamel])
                ball.scale = .init(repeating: 0.087)
                ball.position = [x + Float(j % 3 - 1) * 0.089, y + (j < 3 ? -0.046 : 0.046), 0.1]
                contents.addChild(ball)
            }
        }
        for x: Float in [-0.151, 0.151] {
            block(contents, [0.009, 0.441, 0.086], [x, 0, 0.096], Self.brass, 0.003)
        }
        block(contents, [0.917, 0.01, 0.084], [0, 0, 0.095], finish, 0.003)
    }

    private func discs() {
        let wood = YashiCraft.finish(UIColor(rgb: 0xffe4c8), roughness: 0.4, wood: true)
        let mesh = YashiCraft.turned(
            [
                (0, 0), (0.45, 0), (0.49, 0.04), (0.49, 0.33), (0.465, 0.38),
                (0.41, 0.38), (0.4, 0.36), (0, 0.36),
            ], sides: 48)
        for (row, letters) in ["車馬象將士砲", "俥傌相帥仕炮"].enumerated() {
            for (i, c) in letters.enumerated() {
                let disc = ModelEntity(mesh: mesh, materials: [wood])
                disc.scale = .init(repeating: 0.144)
                disc.position = [Float(i) * 0.15 - 0.375, row == 0 ? 0.104 : -0.104, 0.1]
                contents.addChild(disc)
                let text = Text(verbatim: String(c)).font(.system(size: 76, weight: .heavy, design: .serif))
                    .frame(width: 104, height: 104).overlay(Circle().strokeBorder(lineWidth: 3))
                    .foregroundStyle(row == 0 ? Color.black : Color(red: 0.67, green: 0.04, blue: 0.02))
                imprint(text, on: disc, size: [0.82, 0.82], at: [0, 0, 0.369])
            }
        }
        block(contents, [0.918, 0.019, 0.083], [0, 0, 0.095], finish)
    }

    private func carvings() {
        for i in 0..<4 {
            let piece = ChessPiece(side: i.isMultiple(of: 2) ? .white : .black, kind: i < 2 ? .knight : .king)
            let figure = YashiModels.shared.model(for: .chess(piece))
            figure.orientation = simd_quatf(angle: -1.18, axis: Self.axis)
            figure.scale = [0.245, 0.163, i < 2 ? 0.224 : 0.19]
            contents.addChild(figure)
            let bounds = figure.visualBounds(relativeTo: contents)
            figure.position = [Float(i) * 0.222 - 0.333, -bounds.center.y, 0.057 - bounds.min.z]
        }
    }

    private func tiles() {
        for i in 0..<6 {
            let red = i.isMultiple(of: 2)
            let lacquer = YashiCraft.finish(UIColor(rgb: red ? 0xa42f1d : 0x345830), roughness: 0.35)
            let x: Float = red ? -0.22 : 0.22
            let y = Float(1 - i / 2) * 0.143
            block(contents, [0.381, 0.135, 0.051], [x, y, 0.097], lacquer, 0.012)
            block(contents, [0.361, 0.120, 0.008], [x, y, 0.123], Self.brass, 0.003)
            block(contents, [0.353, 0.112, 0.008], [x, y, 0.126], lacquer, 0.003)
            let mark = Image(systemName: "star.fill").font(.system(size: 83)).frame(width: 112, height: 112)
                .foregroundStyle(
                    .linearGradient(colors: [.white, .yellow, .orange], startPoint: .top, endPoint: .bottom))
            imprint(mark, on: contents, size: [0.123, 0.123], at: [x, y, 0.131])
        }
    }
}

extension UIColor {
    fileprivate convenience init(rgb: Int) {
        self.init(
            red: CGFloat((rgb >> 16) & 255) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
            blue: CGFloat(rgb & 255) / 255, alpha: 1)
    }
}
