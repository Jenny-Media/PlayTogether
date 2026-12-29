import RealityKit
import SwiftUI

extension YashiOutline {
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
