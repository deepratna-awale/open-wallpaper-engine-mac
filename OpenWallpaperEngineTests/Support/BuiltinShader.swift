import Foundation
@testable import OpenWallpaperEngine

/// What a built-in shader of the WE assets under test reads, for tests whose expectation follows
/// the asset build (build 27318331 dropped `ADDITIVE` and `ALPHATOCOVERAGE` from generic4 and
/// genericimage4, and made genericimage4's normal map set its format combo).
enum BuiltinShader {
    private static func load(_ shader: String) throws -> (vertex: ShaderSource, fragment: ShaderSource) {
        let loader = ShaderSourceLoader(roots: [ShaderVariantTests.weAssets])
        return (try loader.load(shader, stage: .vertex), try loader.load(shader, stage: .fragment))
    }

    /// `shader`'s fragment stage with its includes inlined.
    static func fragmentText(_ shader: String) throws -> String {
        try load(shader).fragment.text
    }

    /// Whether either stage of `shader` names `combo`.
    static func reads(_ combo: String, in shader: String) throws -> Bool {
        let stages = try load(shader)
        return [stages.vertex.text, stages.fragment.text].contains { $0.range(of: "\\b\(combo)\\b", options: .regularExpression) != nil }
    }

    /// `value` where `shader` names `combo`, else nil: what a variant built from it holds.
    static func expected(_ combo: String, _ value: Int, in shader: String) throws -> Int? {
        try reads(combo, in: shader) ? value : nil
    }
}
