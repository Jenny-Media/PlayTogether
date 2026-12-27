import RealityKit
import SwiftUI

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

    private var points: [SIMD2<Float>] {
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

    @MainActor func extrusion() -> MeshResource {
        let ring = points
        var mesh = MeshDescriptor(name: "Carved edge")
        var vertices = [SIMD3<Float>]()
        var normals = [SIMD3<Float>]()
        var uv = [SIMD2<Float>]()
        var triangles = [UInt32]()
        // Keep the top and lower face normals separate from the side bevels.
        for top in [true, false] {
            let start = UInt32(vertices.count)
            for p in [SIMD2<Float>.zero] + ring {
                vertices.append([p.x, p.y, top ? 0.5 : -0.5])
                normals.append([0,0,top ? 1 : -1])
                uv.append([p.x + 0.5, p.y + 0.5])
            }
            for i in ring.indices {
                let a = start + 1 + UInt32(i), b = start + 1 + UInt32((i + 1) % ring.count)
                triangles += top ? [start,b,a] : [start,a,b]
            }
        }
        for i in 0...ring.count {
            let p = ring[i % ring.count]
            let tangent = ring[(i + 1) % ring.count] - ring[(i + ring.count - 1) % ring.count]
            let n = simd_normalize(SIMD3<Float>(-tangent.y,tangent.x,0))
            let k = UInt32(vertices.count)
            for z: Float in [-0.5,0.5] {
                vertices.append([p.x,p.y,z])
                normals.append(n)
                uv.append([Float(i) / Float(ring.count), z + 0.5])
            }
            if i > 0 { triangles += [k-2,k-1,k, k-1,k+1,k] }
        }
        mesh.positions = .init(vertices)
        mesh.normals = .init(normals)
        mesh.textureCoordinates = .init(uv)
        mesh.primitives = .triangles(triangles)
        return YashiCraft.mesh(mesh)
    }
}

struct YashiCarving: View {
    let outline: YashiOutline

    var body: some View {
        Image(uiImage: YashiCraft.grain).resizable().clipShape(outline)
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
