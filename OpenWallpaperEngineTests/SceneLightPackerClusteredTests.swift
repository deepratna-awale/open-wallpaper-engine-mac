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
        // `w`: the default penumbra 1, × 0.7, halved for a point.
        XCTAssertEqual(element(packed.arrays, "g_LCluster_Extra", 0), SIMD4(1, 0, 0, 0.35))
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

    /// The soft shadows' inputs: each point and spot's penumbra in `Extra.w` (0.7 of the authored
    /// one, halved for a point), and per cascade of a shadowed directional that penumbra and the
    /// cascade's depth range over its box (`SceneShadowViews.cascadePairs`).
    func testSoftShadowPenumbraAndCascadeParams() {
        var spot = light(.spot, shadow: true)
        spot.penumbra = 4
        var point = light(.point)
        point.penumbra = 4
        var sun = light(.directional, shadow: true)
        sun.penumbra = 2
        sun.cascadeDistances = SIMD3(2, 8, 40)
        let packed = pack([entry(spot), entry(point), entry(sun)], budget: WELightConfig(directional: 1, directionalShadow: 1))
        // The list's order is the packer's, not the scene's: find each by its flags.
        let extras = (0..<2).map { element(packed.arrays, "g_LCluster_Extra", $0) }
        XCTAssertEqual(extras.first { $0.y == 5 }?.w ?? 0, 2.8, accuracy: 1e-6, "the shadowed spot")
        XCTAssertEqual(extras.first { $0.y == 0 }?.w ?? 0, 1.4, accuracy: 1e-6, "the plain point")
        // The spot's projection info turns its map's depth back into the distance from the light,
        // as `LinearizeShadowDepth` (`common_pbr_2.h`) reads it: |(y − d·w) / (d·z − x)|.
        let spotIndex = Int(extras.first { $0.y == 5 }?.z ?? -1)
        let info = element(packed.arrays, "g_LCluster_PointProjection", spotIndex)
        for distance: Float in [0.5, 1.5, 2.9] {
            let clip = SceneVolumetricLight.spotPerspective(light: spot, orthographic: false) * SIMD4(0, 0, -distance, 1)
            let depth = clip.z / clip.w
            XCTAssertEqual(abs((info.y - depth * info.w) / (depth * info.z - info.x)), distance, accuracy: distance * 1e-4)
        }
        // (2, 32), (8, 32), (40, max(60, 32)).
        for (cascade, ratio) in [(0, Float(16)), (1, 4), (2, 1.5)] {
            let params = element(packed.arrays, "g_LFeature_ShadowParams", cascade)
            XCTAssertEqual(params.x, 1.4, accuracy: 1e-6)
            XCTAssertEqual(params.y, ratio, accuracy: 1e-6)
            XCTAssertEqual(params.z, 0)
            XCTAssertEqual(params.w, 0)
        }
    }

    /// With soft shadows at high or ultra a shadowed point's faces narrow so the widest filter
    /// stays inside each (build 27428392's 0x14028df45…): `Direction.xy`, the shadow pass and the
    /// receivers all see the narrowed projection. Without them, or below high, it is WE's FOV's.
    func testSoftShadowsNarrowAPointsFaces() {
        var point = light(.point, shadow: true)
        point.radius = 20
        let unnarrowed = 1 / tan(46 * Float.pi / 180)
        // Map 512 at high: faces 256 × 170; r = 0.35 × 12 = 4.2 texels.
        let high = SceneShadowViews.pointProjection(point, quality: 3, orthographic: false, softShadowMapSize: 512)
        XCTAssertEqual(high.columns.0.x, 1 - 2 * (4.2 + 1) / 256, accuracy: 1e-5)
        XCTAssertEqual(high.columns.1.y, 1 - 2 * (4.2 + 1) / 170, accuracy: 1e-5)
        XCTAssertLessThan(high.columns.0.x, unnarrowed)
        let plain = SceneShadowViews.pointProjection(point, quality: 3, orthographic: false)
        XCTAssertEqual(plain.columns.0.x, unnarrowed, accuracy: 1e-5)
        XCTAssertEqual(SceneShadowViews.pointProjection(point, quality: 2, orthographic: false, softShadowMapSize: 256),
                       SceneShadowViews.pointProjection(point, quality: 2, orthographic: false), "below high: WE's FOV")
        // A huge penumbra stops at a quarter of the face less two texels: 1 − 2(63.5 + 1)/256.
        point.penumbra = 1000
        XCTAssertEqual(SceneShadowViews.pointProjection(point, quality: 4, orthographic: false, softShadowMapSize: 512).columns.0.x,
                       1 - 2 * 64.5 / 256, accuracy: 1e-5)

        point.penumbra = 1
        var soft = SceneLightPacker.ShadowContext(quality: 3, eye: SIMD3(0, 0, 10), forward: SIMD3(0, 0, -1), orthographic: false)
        soft.softShadows = true
        let packed = pack([entry(point)], context: soft)
        XCTAssertEqual(element(packed.arrays, "g_LCluster_Direction", 0).x, high.columns.0.x, accuracy: 1e-6)
        XCTAssertEqual(element(packed.arrays, "g_LCluster_Direction", 0).y, high.columns.1.y, accuracy: 1e-6)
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
