import Foundation
import simd

/// A triangle a `collisionmodelstatic` operator collides particles with, in the particles' space.
struct ParticleTriangle: Equatable {
    var a: SIMD3<Float>
    var b: SIMD3<Float>
    var c: SIMD3<Float>
}

/// The triangles of the model a `collisionmodelstatic` operator links, in the model's own space:
/// each drawn mesh's triangle list, read once per geometry revision and carried into the
/// particles' space every frame (`placed(world:)`).
struct ParticleStaticMesh {
    /// The most placements one operator's record can address (its count is 16 bits).
    static let maximumTriangles = 0xFFFF

    /// Each triangle's corners, three to a triangle, in the model's space.
    private(set) var corners: [SIMD3<Float>] = []

    var triangleCount: Int { corners.count / 3 }

    /// Appends a mesh's triangles: `indexCount` indices (16 or 32 bits) into `vertices`, laid out
    /// as `format`, whose position is its first three floats. Indices past the vertices read a zero
    /// vertex, as the model draws them (`SceneModelRenderer.makeMeshBuffers`). Degenerate triangles
    /// are left out. Returns false once the mesh can't take more (`maximumTriangles`).
    @discardableResult
    mutating func append(vertices: Data, format: MDLVertexFormat, indices: Data, uint32: Bool, indexCount: Int) -> Bool {
        guard let offset = format.offset(of: .position) ?? format.offset(of: .positionVec4) else { return true }
        let vertexStride = format.stride
        guard vertexStride > 0 else { return true }
        let vertexCount = vertices.count / vertexStride
        let indexSize = uint32 ? 4 : 2
        let count = min(indexCount, indices.count / indexSize) / 3 * 3
        guard count > 0 else { return true }
        let points: [SIMD3<Float>] = vertices.withUnsafeBytes { raw in
            (0..<vertexCount).map { vertex in
                let base = vertex * vertexStride + offset
                return SIMD3(raw.loadUnaligned(fromByteOffset: base, as: Float.self),
                             raw.loadUnaligned(fromByteOffset: base + 4, as: Float.self),
                             raw.loadUnaligned(fromByteOffset: base + 8, as: Float.self))
            }
        }
        return indices.withUnsafeBytes { raw -> Bool in
            func index(_ i: Int) -> Int {
                uint32 ? Int(raw.loadUnaligned(fromByteOffset: i * 4, as: UInt32.self))
                       : Int(raw.loadUnaligned(fromByteOffset: i * 2, as: UInt16.self))
            }
            func point(_ i: Int) -> SIMD3<Float> {
                let vertex = index(i)
                return vertex < points.count ? points[vertex] : .zero
            }
            for first in stride(from: 0, to: count, by: 3) {
                guard triangleCount < Self.maximumTriangles else { return false }
                let a = point(first), b = point(first + 1), c = point(first + 2)
                guard simd_length_squared(simd_cross(b - a, c - a)) > 0 else { continue }
                corners += [a, b, c]
            }
            return true
        }
    }

    /// The triangles through `world` (the model's world matrix brought into the particles' space).
    func placed(world: simd_float4x4) -> [ParticleTriangle] {
        func apply(_ p: SIMD3<Float>) -> SIMD3<Float> {
            let h = world * SIMD4<Float>(p, 1)
            return SIMD3(h.x, h.y, h.z)
        }
        return stride(from: 0, to: corners.count, by: 3).map { first in
            ParticleTriangle(a: apply(corners[first]), b: apply(corners[first + 1]), c: apply(corners[first + 2]))
        }
    }
}
