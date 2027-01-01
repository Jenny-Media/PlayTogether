import simd
import SwiftUI
import UIKit

/// The two raw PNGs are also loaded by RealityKit. Read the same files for
/// SwiftUI instead of assuming that they live in an asset catalog.
enum BoardTimber {
    static let kaya = load("Kaya") ?? UIImage()
    static let walnut = load("Walnut") ?? kaya

    private static func load(_ name: String) -> UIImage? {
        guard let path = Bundle.main.path(forResource: name, ofType: "png") else { return nil }
        return UIImage(contentsOfFile: path)
    }
}

/// The free board already has physical grip rails. For flat presentations
/// draw a narrow cut of the same walnut behind the edge, outside the grid.
/// A background never changes cell positions, input areas or layout.
struct BoardRim: View {
    let corner: CGFloat
    // The visionOS window reserves the full graspable rail instead of
    // shrinking the playfield for a second, decorative lip inside it.
    var rail: CGFloat?
    #if os(visionOS)
    private var show: Bool { rail != nil }
    #else
    private let show = true
    #endif

    var body: some View {
        if show {
            GeometryReader { proxy in
                let width = min(proxy.size.width, proxy.size.height)
                let lip = rail ?? min(7, width * 0.012)
                let shape = RoundedRectangle(cornerRadius: rail == nil ? corner + lip : corner, style: .continuous)
                Image(uiImage: BoardTimber.walnut).resizable()
                    .clipShape(shape)
                    .overlay {
                        shape.strokeBorder(.linearGradient(colors: [.white.opacity(0.38), .black.opacity(0.42)],
                                                           startPoint: .top, endPoint: .bottom), lineWidth: 1)
                    }
                    .padding(-lip)
                    .shadow(color: .black.opacity(0.19), radius: min(5, lip * 0.65), y: min(4, lip * 0.55))
            }
            .accessibilityHidden(true).allowsHitTesting(false)
        }
    }
}

struct YashiGrain: View {
    let radius: CGFloat
    var body: some View {
        let edge = RoundedRectangle(cornerRadius: radius, style: .continuous)
        Image(uiImage: BoardTimber.kaya).resizable()
            .saturation(0.86)
            .colorMultiply(Color(red: 1, green: 0.945, blue: 0.90))
            .overlay {
                LinearGradient(colors: [.white.opacity(0.22), .clear, Color.brown.opacity(0.13)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
            }
            .clipShape(edge)
            .overlay {
                edge.strokeBorder(LinearGradient(colors: [.white.opacity(0.82), .clear, .brown.opacity(0.68)],
                                                 startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: min(3, radius * 0.10))
            }
    }
}

/// The cloth, edge and 3D extrusion share an outline. Both concave outlines
/// are star-shaped around the origin, so a single triangle fan fills each cap.
enum YashiOutline: Shape, Sendable {
    case star, cross

    private var corners: [SIMD2<Float>] {
        switch self {
        case .star:
            // 121 sockets occupy a 13 x 14.86 board. Broaden the inner
            // corners to leave timber around the outer row of every camp.
            return (0..<12).map { i in
                let angle = Float(i) * .pi / 6
                let r: Float = i.isMultiple(of: 2) ? 1.052 : 0.642
                return [0.57735 * r * sin(angle), 0.50 * r * cos(angle)]
            }
        case .cross:
            let h: Float = 0.5, s: Float = 0.158
            return [[-s,h],[s,h],[s,s],[h,s],[h,-s],[s,-s],[s,-h],[-s,-h],[-s,-s],[-h,-s],[-h,s],[-s,s]]
        }
    }

    var points: [SIMD2<Float>] {
        let v = corners
        var path: [SIMD2<Float>] = []
        for i in v.indices {
            let p = v[i]
            let before = v[(i + v.count - 1) % v.count]
            let after = v[(i + 1) % v.count]
            let size: Float = self == .star && i.isMultiple(of: 2) ? 0.065 : 0.023
            let a = simd_normalize(before - p) * size
            let b = simd_normalize(after - p) * size
            for k in 0...6 {
                let t = Float(k) / 6
                path.append(p + a * ((1 - t) * (1 - t)) + b * (t * t))
            }
        }
        return path
    }

    func path(in rect: CGRect) -> Path {
        Path { path in
            let nodes = points.map { p in
                CGPoint(x: rect.midX + CGFloat(p.x) * rect.width, y: rect.midY - CGFloat(p.y) * rect.height)
            }
            path.addLines(nodes)
            path.closeSubpath()
        }
    }
}

struct YashiCarving: View {
    let outline: YashiOutline

    var body: some View {
        Image(uiImage: BoardTimber.kaya).resizable().clipShape(outline)
            .overlay {
                outline.stroke(LinearGradient(colors: [.white.opacity(0.6), .brown.opacity(0.75)],
                                              startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 2)
            }
            .background {
                outline.fill(Color(red: 0.41, green: 0.20, blue: 0.085))
                    .offset(y: 4).shadow(color: .black.opacity(0.4), radius: 8, y: 6)
            }
    }
}
