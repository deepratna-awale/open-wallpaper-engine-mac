import XCTest
import Metal
@testable import OpenWallpaperEngine

/// Build 27318331's Quick Effects (`assets/quickeffects`): the shaders a Quick Effects wallpaper
/// draws with that no other wallpaper does. The heat haze and water ripple effects keep theirs in
/// their own folders, which WE reads as asset roots; the reactive fog's ground is drawn with
/// `shaders/quickeffects/reactivefog`.
final class QuickEffectsAssetTests: XCTestCase {
    func testEveryQuickEffectShaderBuildsAPipeline() throws {
        let assets = try Fixtures.assets()
        let quickEffects = assets.appending(path: "quickeffects")
        guard FileManager.default.fileExists(atPath: quickEffects.path) else { throw XCTSkip("the assets have no Quick Effects") }
        let device = try XCTUnwrap(MTLCreateSystemDefaultDevice())
        let translator = ShaderVariantTranslator(compiler: InProcessShaderCompiler(), cacheDirectory: nil, failureDirectory: nil)
        let pairs: [(root: URL, shader: String)] = [
            (quickEffects.appending(path: "heathaze"), "quickeffects/heathaze"),
            (quickEffects.appending(path: "waterripple"), "quickeffects/waterripple"),
            (assets, "quickeffects/reactivefog"),
        ]
        var failures: [String] = []
        for (root, shader) in pairs {
            let loader = ShaderSourceLoader(roots: [root, assets])
            do {
                let vertex = try loader.load(shader, stage: .vertex), fragment = try loader.load(shader, stage: .fragment)
                for overrides in [[String: Int](), ["PERSPECTIVE": 1]] {
                    let combos = ShaderVariantTranslator.resolveCombos(vertex: vertex, fragment: fragment, overrides: [overrides],
                                                                       boundTextureSlots: [0, 1])
                    _ = try ShaderVariantTests.makePipeline(try translator.variant(vertex: vertex, fragment: fragment, combos: combos),
                                                            device: device)
                }
            } catch {
                failures.append("\(shader): \(String(describing: error).prefix(300))")
            }
        }
        XCTAssertEqual(failures, [])
    }
}
