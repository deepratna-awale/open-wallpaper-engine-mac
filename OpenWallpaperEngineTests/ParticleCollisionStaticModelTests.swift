import XCTest
import AppKit
import Metal
import simd
@testable import OpenWallpaperEngine

/// `collisionmodelstatic` (#746): the operator and its link, a model's triangles read from its
/// meshes, their placements, and a simulated system colliding with them.
final class ParticleCollisionStaticModelTests: XCTestCase {
    // MARK: - The operator and its link

    func testTheOperatorIsLinkedByItsOrdinalAmongTheStaticOperators() throws {
        let json = #"""
        {"emitter": [{"name": "layerimage"}, {"name": "sphererandom"}],
         "operator": [{"name": "collisionmodelstatic", "collisionbehavior": "delete", "collisionprecision": "coarse"},
                      {"name": "collisionmodel"},
                      {"name": "collisionmodelstatic", "bouncefactor": 0.25, "flags": 8}]}
        """#
        let particles = try JSONDecoder().decode(WEParticleSystem.self, from: Data(json.utf8))
        let object = try JSONDecoder().decode(WESceneObject.self, from: Data(#"""
        {"id": 1, "name": "p", "particle": "p.json",
         "dependencies": [{"id": 7, "type": "emitterimage", "index": 0}, {"id": 42, "type": "collisionmodel", "index": 1},
                          {"id": 50, "type": "collisionmodelstatic", "index": 0},
                          {"id": 51, "type": "collisionmodelstatic", "index": 1}]}
        """#.utf8))
        let configuration = ParticleSystemBuilder.build(
            "p.json", particleSystem: particles, object: object, world: .identity, overrides: SceneParticleOverrides(),
            sceneSize: SIMD2(1000, 1000), source: .image(NSImage()), spriteSheet: nil, material: WEMaterial(),
            materialPlan: nil, pixelUnits: false)
        let collisions = configuration.program.operators.compactMap(\.collision)
        XCTAssertEqual(collisions.map(\.staticModelIndex), [0, nil, 1])
        XCTAssertEqual(collisions.map(\.modelIndex), [nil, 1, nil], "the capsule operator keeps its slot after the layerimage emitter")
        XCTAssertEqual(collisions[0].behavior, .delete)
        XCTAssertEqual(collisions[2].behavior, .bounce)
        XCTAssertEqual(collisions[2].bounceFactor, 0.25)
        XCTAssertNil(collisions[2].controlPoint)
        XCTAssertEqual(ParticleCollision.linkedStaticModels(object.dependencies ?? []), [0: "50", 1: "51"])
        XCTAssertEqual(ParticleCollision.linkedModels(object.dependencies ?? []), [1: "42"])
    }

    /// Quick Effects links its weather-depth mesh by id 9007199254740991 (`quickeffects.js` `meshId`):
    /// a dependency keeps an id past Int32 whole (issue #782); one past ±2^53 isn't an id.
    func testADependencyKeepsAnIdPastInt32() throws {
        let object = try JSONDecoder().decode(WESceneObject.self, from: Data(#"""
        {"id": 1, "name": "p", "particle": "p.json",
         "dependencies": [{"id": 9007199254740991, "type": "collisionmodelstatic", "index": 0}, 4294967296]}
        """#.utf8))
        XCTAssertEqual(object.dependencies, [.link(id: 9_007_199_254_740_991, type: "collisionmodelstatic", index: 0), .id(4_294_967_296)])
        XCTAssertEqual(ParticleCollision.linkedStaticModels(object.dependencies ?? []), [0: "9007199254740991"])
        XCTAssertThrowsError(try JSONDecoder().decode(WEObjectDependency.self, from: Data(#"{"id": 1e300, "type": "x"}"#.utf8)))
    }

    // MARK: - Triangles

    private static func bytes<T>(_ values: [T]) -> Data { values.withUnsafeBytes { Data($0) } }

    func testAMeshsTrianglesComeFromItsPositionsAndIndices() throws {
        // Position, then a normal: the position is read past nothing, the stride skips the normal.
        let format = MDLVertexFormat(rawValue: MDLVertexAttribute.position.mask | MDLVertexAttribute.normal.mask)
        XCTAssertEqual(format.stride, 24)
        let corners: [SIMD3<Float>] = [SIMD3(0, 10, 0), SIMD3(4, 10, 0), SIMD3(4, 10, 3), SIMD3(0, 10, 3)]
        let floats: [Float] = corners.flatMap { [$0.x, $0.y, $0.z, 0, 1, 0] }
        let vertices = Self.bytes(floats)
        XCTAssertEqual(vertices.count, 4 * 24)
        // Two triangles, a degenerate one (left out) and one indexing past the vertices (a zero corner).
        let indices = Self.bytes([UInt16(0), 1, 2, 0, 2, 3, 0, 0, 1, 0, 1, 9])
        var mesh = ParticleStaticMesh()
        XCTAssertTrue(mesh.append(vertices: vertices, format: format, indices: indices, uint32: false, indexCount: 12))
        XCTAssertEqual(mesh.triangleCount, 3)
        var world = matrix_identity_float4x4
        world.columns.3 = SIMD4(100, 0, -5, 1)
        let placed = mesh.placed(world: world)
        XCTAssertEqual(placed[0], ParticleTriangle(a: SIMD3(100, 10, -5), b: SIMD3(104, 10, -5), c: SIMD3(104, 10, -2)))
        XCTAssertEqual(placed[1].c, SIMD3(100, 10, -2))
        XCTAssertEqual(placed[2].c, SIMD3(100, 0, -5), "an index past the vertices reads a zero vertex")

        var wide = ParticleStaticMesh()
        let indices32 = Self.bytes([UInt32(0), 1, 2])
        XCTAssertTrue(wide.append(vertices: vertices, format: format, indices: indices32, uint32: true, indexCount: 3))
        XCTAssertEqual(wide.triangleCount, 1)
        var noPosition = ParticleStaticMesh()
        noPosition.append(vertices: vertices, format: MDLVertexFormat(rawValue: MDLVertexAttribute.normal.mask),
                          indices: indices, uint32: false, indexCount: 12)
        XCTAssertEqual(noPosition.triangleCount, 0, "a mesh without positions has nothing to collide with")
    }

    func testTrianglesArePlacedInTheSceneWithTheirCorners() {
        let collision = ParticleCollision(shape: .staticModel(index: 0), behavior: .slide, bounceFactor: 0.2)
        let triangle = ParticleTriangle(a: SIMD3(1, 2, 3), b: SIMD3(4, 5, 6), c: SIMD3(7, 8, 9))
        let placed = collision.placed(triangles: [triangle])
        XCTAssertEqual(placed.count, 1)
        XCTAssertEqual(placed[0].kind, .triangle)
        XCTAssertEqual(placed[0].shape, SIMD4(1, 2, 3, 0))
        XCTAssertEqual(placed[0].axis, SIMD4(4, 5, 6, 0))
        XCTAssertEqual(placed[0].extra, SIMD4(7, 8, 1, 9), "c's x and y, the scene flag, c's z")
        XCTAssertEqual(placed[0].response.x, -1.2, accuracy: 1e-6)
        XCTAssertEqual(placed[0].response.y, Float(ParticleCollision.Behavior.slide.rawValue))
        XCTAssertTrue(collision.placed(controlPoint: { _ in .zero }).isEmpty)
    }

    // MARK: - Simulation

    private var gpu: ParticleGPUStepper!

    override func setUpWithError() throws {
        gpu = try ParticleGPUStepper()
        gpu.sceneSize = SIMD2(1280, 720)
    }

    /// A floor at y 430 under the emitter, 300…700 across and deep in z, as two triangles.
    private let floor = [ParticleTriangle(a: SIMD3(300, 430, -500), b: SIMD3(700, 430, -500), c: SIMD3(700, 430, 500)),
                         ParticleTriangle(a: SIMD3(300, 430, -500), b: SIMD3(700, 430, 500), c: SIMD3(300, 430, 500))]

    func testFallingParticlesHitTheModelsTriangles() throws {
        let texture = try gpu.texture()
        var plain = ParticleTestSystem()
        plain.gravity = SIMD2(0, -400)
        plain.worldSpace = true
        let free = ParticleSystemRuntime(texture: texture, configuration: plain.configuration, seed: 7)
        for _ in 0..<120 {
            gpu.step(free, inputs: ParticleFrameInputs.advance(free, deltaTime: 1 / 60, cursor: .zero))
        }
        let freeParticles = gpu.particles(free)
        XCTAssertGreaterThan(freeParticles.filter { $0.position.y < 420 }.count, 50, "without the floor they fall past it")
        for behavior in [ParticleCollision.Behavior.bounce, .slide, .stop, .delete] {
            var system = plain
            var model = ParticleOperator(.collision)
            model.collision = ParticleCollision(shape: .staticModel(index: 0), behavior: behavior, bounceFactor: 0.7)
            system.operators = [model]
            var configuration = system.configuration
            configuration.staticCollisionModels = [0: "floor"]
            let runtime = ParticleSystemRuntime(texture: texture, configuration: configuration, seed: 7)
            let provider = { [floor] (id: String) -> [ParticleTriangle] in id == "floor" ? floor : [] }
            for _ in 0..<120 {
                let inputs = ParticleFrameInputs.advance(runtime, deltaTime: 1 / 60, cursor: .zero, modelTriangles: provider)
                XCTAssertEqual(inputs.collisions.count, 2)
                XCTAssertEqual(inputs.operators.last?.header.z, 0 | 2 << 16, "the operator's triangles")
                gpu.step(runtime, inputs: inputs)
            }
            let particles = gpu.particles(runtime)
            let overFloor = particles.filter { $0.position.x > 310 && $0.position.x < 690 }
            if behavior == .delete {
                XCTAssertLessThan(particles.count, freeParticles.count - 20, "delete: particles hitting the floor die")
                // Only those that died in the last step are still listed, where they crossed it.
                let below = overFloor.filter { $0.position.y < 429.9 }.count
                let freeBelow = freeParticles.filter { $0.position.x > 310 && $0.position.x < 690 && $0.position.y < 429.9 }.count
                XCTAssertLessThan(below * 5, freeBelow, "delete: those that crossed the floor are gone")
            } else {
                XCTAssertTrue(overFloor.allSatisfy { $0.position.y > 429.9 }, "\(behavior): none passes through the floor")
                XCTAssertGreaterThan(particles.count, 50, "\(behavior)")
                XCTAssertGreaterThan(overFloor.filter { $0.position.y < 460 }.count, 10, "\(behavior): held on the floor")
            }
        }
    }

    func testAnUnlinkedStaticOperatorCollidesWithNothing() throws {
        let texture = try gpu.texture()
        var system = ParticleTestSystem()
        var model = ParticleOperator(.collision)
        model.collision = ParticleCollision(shape: .staticModel(index: 0))
        var plane = ParticleOperator(.collision)
        plane.collision = ParticleCollision(shape: .plane(normal: SIMD3(0, 1, 0), distance: -60))
        system.operators = [model, plane]
        let runtime = ParticleSystemRuntime(texture: texture, configuration: system.configuration)
        let inputs = ParticleFrameInputs.advance(runtime, deltaTime: 1 / 60, cursor: .zero,
                                                 modelTriangles: { _ in XCTFail("no link, no lookup"); return [] })
        XCTAssertEqual(inputs.collisions.count, 1)
        XCTAssertEqual(inputs.collisions.first?.kind, .plane)
        let records = inputs.operators.filter { $0.header.x == ParticleOperatorKind.collision.rawValue }
        XCTAssertEqual(records.map(\.header.z), [0, 0 | 1 << 16])
    }
}
