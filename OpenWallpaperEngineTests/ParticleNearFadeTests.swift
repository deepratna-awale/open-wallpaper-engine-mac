import XCTest
import simd
@testable import OpenWallpaperEngine

/// `g_ParticleNearFadePlane` (#730): WE's plane (0x14033d7e8) fades a sprite in over the first
/// 0.05 view units past the near plane. The capture of WE 2.9.0.50 (build 27428392) that settles
/// it: squares 0.25…8 units from the eye are fully white with `nearz` 0.01, and with `nearz` 1
/// the ones at 1.5…8 are, the nearer ones clipped.
final class ParticleNearFadeTests: XCTestCase {
    /// The alpha factor `genericparticle.frag` applies to a point `depth` units in front of the eye.
    private func fade(depth: Float, projection: simd_float4x4, reversedDepth: Bool) -> Float {
        let plane = ParticleMaterialUniforms.nearFadePlane(projection: projection, reversedDepth: reversedDepth)
        let x = simd_clamp(simd_dot(projection * SIMD4(0, 0, -depth, 1), plane), 0, 1)
        return x * x * (3 - 2 * x)
    }

    private func perspective(near: Float) -> simd_float4x4 {
        SceneCamera.perspective(fovDegrees: 50, aspect: 16 / 9, near: near, far: 1000)
    }

    func testTheCapturedDistancesDrawUnfadedAtEitherNearPlane() {
        for (near, distances) in [(Float(0.01), [0.25, 0.5, 1, 1.5, 2, 3, 5, 8]), (1, [1.5, 2, 3, 5, 8])] as [(Float, [Float])] {
            for depth in distances {
                XCTAssertEqual(fade(depth: depth, projection: perspective(near: near), reversedDepth: true), 1,
                               accuracy: 1e-5, "nearz \(near), \(depth) units")
            }
        }
    }

    func testASpriteFadesInOverAFifthOfATenthPastTheNearPlane() {
        let projection = perspective(near: 1)
        XCTAssertEqual(fade(depth: 1, projection: projection, reversedDepth: true), 0, accuracy: 1e-4)
        XCTAssertEqual(fade(depth: 1.025, projection: projection, reversedDepth: true), 0.5, accuracy: 1e-3)
        XCTAssertEqual(fade(depth: 1.05, projection: projection, reversedDepth: true), 1, accuracy: 1e-4)
    }

    /// The old stand-in, clip w, dimmed the 0.25-unit square to about 0.16.
    func testTheNearestCapturedSquareIsNotDimmed() {
        XCTAssertGreaterThan(fade(depth: 0.25, projection: perspective(near: 0.01), reversedDepth: true), 0.999)
    }

    /// An orthographic scene's projection (reversed, z −2000…2000): the near plane is at z 2000.
    func testAnOrthographicSceneFadesOnlyAtItsNearPlane() {
        let projection = SceneCamera.orthographic(size: SIMD2(1920, 1080))
        let plane = ParticleMaterialUniforms.nearFadePlane(projection: projection, reversedDepth: true)
        func value(z: Float) -> Float { simd_dot(projection * SIMD4(0, 0, z, 1), plane) }
        XCTAssertEqual(value(z: 2000), 0, accuracy: 1e-3)
        XCTAssertEqual(value(z: 1999.95), 1, accuracy: 1e-3)
        XCTAssertGreaterThan(value(z: 0), 1)
    }

    /// GL's −w…w ortho (the 2D view): near plane z + w = 0. Its tiny step hits WE's 1e-6 floor.
    func testAGLOrthoUsesTheMinusWPlaneAndTheStepFloor() {
        let projection = PassMatrices.ortho(left: 0, right: 100, bottom: 100, top: 0, near: -100_000, far: 100_000)
        let plane = ParticleMaterialUniforms.nearFadePlane(projection: projection, reversedDepth: false)
        XCTAssertEqual(plane, SIMD4(0, 0, 1e6, 1e6))
        XCTAssertEqual(simd_dot(projection * SIMD4(0, 0, 100_000, 1), plane), 0, accuracy: 1)
        XCTAssertGreaterThan(simd_dot(projection * SIMD4(0, 0, 0, 1), plane), 1)
    }
}
