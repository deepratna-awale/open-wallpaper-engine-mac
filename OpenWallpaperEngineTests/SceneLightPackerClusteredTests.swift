import XCTest
import simd
@testable import OpenWallpaperEngine

/// Build 27318331's light list (`SceneLightPacker.clustered`), checked by what the generated
/// shader (`LightingV1Clustered`) does with each value.
final class SceneLightPackerClusteredTests: XCTestCase {
    private func light(_ kind: WELightKind, radius: Float = 3, exponent: Float = 2, shadow: Bool = false,
                       cookie: Bool = false, intensity: Float = 1) -> SceneLight {
        var light = SceneLight(kind: kind)
        light.color = SIMD3(1, 0.5, 0.25)
        light.intensity = intensity
        light.radius = radius
        light.exponent = exponent
        light.castShadow = shadow
        light.useCookie = cookie
        light.innerCone = 20
        light.outerCone = 40
        return light
    }

    private func entry(_ light: SceneLight, at origin: SIMD3<Float> = .zero, id: String = "",
                       visible: Bool = true) -> SceneLightPacker.Light {
        let local = SceneLocalTransform(origin: SIMD2(origin.x, origin.y), scale: SIMD2(repeating: 1), angle: 0)
        let world = SceneFrameLighting.world(parent: .identity, local: local, depth: SceneLightDepth(originZ: origin.z))
        return SceneLightPacker.Light(light: light, world: world, localOrigin: origin, visible: visible, id: id)
    }

    private let context = SceneLightPacker.ShadowContext(quality: 2, eye: SIMD3(0, 0, 10), forward: SIMD3(0, 0, -1),
                                                         orthographic: false)

    private func pack(_ lights: [SceneLightPacker.Light], budget: WELightConfig = WELightConfig(), shadows: Bool = true,
                      context: SceneLightPacker.ShadowContext? = nil)
        -> (arrays: [String: [Float]], shadows: SceneShadowFrame, cookie: String?) {
        SceneLightPacker.clustered(lights, budget: budget, shadows: shadows, viewForward: SIMD3(0, 0, -1),
                                   shadowContext: context ?? self.context)
    }

    private func element(_ arrays: [String: [Float]], _ name: String, _ index: Int) -> SIMD4<Float> {
        let values = arrays[name] ?? []
        guard values.count >= 4 * index + 4 else { return SIMD4(repeating: .nan) }
        return SIMD4(values[4 * index], values[4 * index + 1], values[4 * index + 2], values[4 * index + 3])
    }

    /// GLSL's smoothstep(0, 1, x), as the shader evaluates the cone.
    private func smoothstep(_ x: Float) -> Float {
        let t = min(max(x, 0), 1)
        return t * t * (3 - 2 * t)
    }

    /// Points and spots come before tubes whatever the scene order, `Counts` splits them, and each
    /// element carries radius in `Origin.w` and exponent in `Color.w`, the order
    /// `ComputePBRLightShadow(…, lightOrigin.w, lightColor.w, …)` takes them in.
    func testPointsAndSpotsPrecedeTubesWithRadiusAndExponentWhereTheShaderReadsThem() {
        let packed = pack([entry(light(.tube, radius: 7, exponent: 5), at: SIMD3(1, 2, 3)),
                           entry(light(.point, radius: 4, exponent: 3, intensity: 2), at: SIMD3(4, 5, 6))])
        XCTAssertEqual(packed.arrays["g_LCluster_Counts"], [1, 1, 0, 0])
        XCTAssertEqual(element(packed.arrays, "g_LCluster_Origin", 0), SIMD4(4, 5, 6, 4))
        XCTAssertEqual(element(packed.arrays, "g_LCluster_Color", 0), SIMD4(2, 1, 0.5, 3))
        XCTAssertEqual(element(packed.arrays, "g_LCluster_Origin", 1), SIMD4(1, 2, 3, 7))
        XCTAssertEqual(element(packed.arrays, "g_LCluster_Color", 1), SIMD4(1, 0.5, 0.25, 5))
        // A plain point's cone factor is smoothstep(0, 1, c·0 + 1) = 1 for every direction.
        XCTAssertEqual(element(packed.arrays, "g_LCluster_Direction", 0).w, 0)
        XCTAssertEqual(element(packed.arrays, "g_LCluster_Extra", 0), SIMD4(1, 0, 0, 0))
        XCTAssertEqual(packed.arrays["g_LCluster_Origin"]?.count, 4 * LightingV1Clustered.lightCapacity)
        XCTAssertEqual(packed.arrays["g_LCluster_Projection"]?.count, 16 * LightingV1Clustered.projectionCapacity)
    }

    /// The spot's scale and bias give the old smoothstep between the cone cosines: full inside the
    /// inner cone, nothing outside the outer one, halfway between.
    func testASpotsConeScaleAndBiasReproduceItsSmoothstep() {
        let packed = pack([entry(light(.spot))])
        let direction = element(packed.arrays, "g_LCluster_Direction", 0)
        let bias = element(packed.arrays, "g_LCluster_Extra", 0).x
        let cosInner = cos(Float(20) * .pi / 180), cosOuter = cos(Float(40) * .pi / 180)
        XCTAssertEqual(smoothstep(cosInner * direction.w + bias), 1, accuracy: 1e-4)
        XCTAssertEqual(smoothstep(cosOuter * direction.w + bias), 0, accuracy: 1e-4)
        XCTAssertEqual(smoothstep((cosInner + cosOuter) / 2 * direction.w + bias), 0.5, accuracy: 1e-4)
        XCTAssertEqual(SIMD3(direction.x, direction.y, direction.z), SIMD3(1, 0, 0))
    }

    /// WE's sort puts points before spots. A shadowed point takes projection 0 with flag 1 alone
    /// (its cube, not a projection), its info and its faces' scale; a shadowed cookie spot takes
    /// projection 1 with flags 1|2|4, gets a map whose rectangle is its transform, and is the
    /// frame's cookie.
    func testShadowAndCookieLightsTakeProjectionsInOrder() {
        let packed = pack([entry(light(.spot, shadow: true, cookie: true), id: "spot"),
                           entry(light(.point, radius: 5, shadow: true), at: SIMD3(0, 0, 2), id: "point")])
        XCTAssertEqual(element(packed.arrays, "g_LCluster_Extra", 0).y, 1)
        XCTAssertEqual(element(packed.arrays, "g_LCluster_Extra", 0).z, 0)
        XCTAssertEqual(element(packed.arrays, "g_LCluster_Extra", 1).y, 7)
        XCTAssertEqual(element(packed.arrays, "g_LCluster_Extra", 1).z, 1)
        XCTAssertEqual(packed.cookie, "spot")
        let spotMap = packed.shadows.maps.first { $0.kind == .spot }
        XCTAssertEqual(spotMap?.transformIndex, 1)
        XCTAssertEqual(element(packed.arrays, "g_LCluster_ProjectionTransform", 1),
                       spotMap?.transform(extent: packed.shadows.extent))
        let pointProjection = SceneShadowViews.pointProjection(light(.point, radius: 5), quality: 2, orthographic: false)
        XCTAssertEqual(element(packed.arrays, "g_LCluster_PointProjection", 0), SceneShadowViews.projectionInfo(pointProjection))
        let scale = element(packed.arrays, "g_LCluster_Direction", 0)
        XCTAssertEqual(scale.x, 1 / tan(SceneShadowViews.pointFieldOfView(quality: 2) / 2 * .pi / 180), accuracy: 1e-5)
        XCTAssertEqual(scale.y, scale.x, accuracy: 1e-6)
        XCTAssertEqual(packed.shadows.maps.first { $0.kind == .point }?.transformIndex, 0)
        XCTAssertNotEqual(element(packed.arrays, "g_LCluster_ProjectionTransform", 0), .zero)
    }

    /// With shadows off a cookie still projects (2|4), a shadow-casting light draws no map, and a
    /// point loses its flags.
    func testWithoutShadowsOnlyCookiesProject() {
        let packed = pack([entry(light(.spot, shadow: true, cookie: true)), entry(light(.point, shadow: true))],
                          shadows: false)
        XCTAssertEqual(element(packed.arrays, "g_LCluster_Extra", 0).y, 0)
        XCTAssertEqual(element(packed.arrays, "g_LCluster_Extra", 1).y, 6)
        XCTAssertTrue(packed.shadows.maps.isEmpty)
    }

    /// The list holds 32 lights and 8 projections: past them a light is dropped, or drawn without
    /// its shadow; invisible lights take nothing.
    func testTheListAndTheProjectionsHaveWEsCapacities() {
        var lights = (0..<10).map { entry(light(.spot, shadow: true), at: SIMD3(0, 0, Float($0))) }
        lights += (0..<30).map { _ in entry(light(.tube)) }
        lights.insert(entry(light(.point), visible: false), at: 0)
        let packed = pack(lights)
        XCTAssertEqual(packed.arrays["g_LCluster_Counts"], [10, 22, 0, 0])
        let flags = (0..<10).map { element(packed.arrays, "g_LCluster_Extra", $0).y }
        XCTAssertEqual(flags.filter { $0 == 5 }.count, 8)
        XCTAssertEqual(flags.filter { $0 == 0 }.count, 2)
        XCTAssertEqual(packed.shadows.maps.count, 8)
    }

    /// The shadowed directionals fill the first `directionalshadow` slots whatever their order,
    /// each with three cascades, and an unused slot points up with no colour.
    func testShadowedDirectionalsComeFirstWithThreeCascadesEach() {
        var plain = light(.directional)
        plain.color = SIMD3(0, 1, 0)
        let packed = pack([entry(plain), entry(light(.directional, shadow: true), id: "sun")],
                          budget: WELightConfig(directional: 3, directionalShadow: 1))
        XCTAssertEqual(element(packed.arrays, "g_LDirectional_Color", 0), SIMD4(1, 0.5, 0.25, 1))
        XCTAssertEqual(element(packed.arrays, "g_LDirectional_Color", 1), SIMD4(0, 1, 0, 1))
        XCTAssertEqual(element(packed.arrays, "g_LDirectional_Color", 2), .zero)
        XCTAssertEqual(element(packed.arrays, "g_LDirectional_Direction", 2), SIMD4(0, 1, 0, 0))
        XCTAssertEqual(packed.shadows.maps.map(\.transformIndex), [0, 1, 2])
        XCTAssertEqual(packed.arrays["g_LFeature_ShadowProjection"]?.count, 3 * 16)
        XCTAssertEqual(packed.arrays["g_LFeature_ShadowParams"]?.count, 3 * 4)
        for cascade in 0..<3 {
            XCTAssertEqual(element(packed.arrays, "g_LFeature_ShadowProjectionTransform", cascade),
                           packed.shadows.maps[cascade].transform(extent: packed.shadows.extent))
        }
    }

    /// The frame lighting takes the list for build 27318331's assets, with no `lightconfig`
    /// needed, and keeps the per-type arrays for older ones.
    func testTheFrameLightingPicksThePackerByTheAssetsBuild() {
        var content = SceneLightingContent()
        content.lights = [SceneLightObject(id: "1", authored: WESceneLight(kind: .point), light: light(.point))]
        let input = SceneFrameLightingInput(local: { _ in SceneLocalTransform(origin: .zero, scale: SIMD2(repeating: 1), angle: 0) },
                                            parentWorld: { _ in .identity }, isVisible: { _ in true },
                                            sceneColor: { _ in nil }, eyePosition: SIMD3(0, 0, 10),
                                            viewForward: SIMD3(0, 0, -1))
        content.settings.clustered = true
        XCTAssertEqual(SceneFrameLighting.frame(content, input: input).arrays["g_LCluster_Counts"], [1, 0, 0, 0])
        content.settings.clustered = false
        content.settings.lightConfig = WELightConfig(point: 1)
        let perType = SceneFrameLighting.frame(content, input: input).arrays
        XCTAssertNil(perType["g_LCluster_Counts"])
        XCTAssertNotNil(perType["g_LPoint_Color"])
    }
}
