import XCTest
@testable import OpenWallpaperEngine

/// The samplers `common_pbr_2.h` declares by name under `SHADERVERSION` 70 and later.
final class EngineBoundSamplerTests: XCTestCase {
    func testEveryShaderSeesWEsShaderVersion() {
        XCTAssertTrue(ShaderPrelude.commonIdentifiers.contains("SHADERVERSION"))
    }

    func testDeclarationsTakeTheEnginesSlotAndTexture() {
        let atlas = ShaderUniformDeclaration(type: "sampler2D", name: "g_TextureShadowAtlas", arrayCount: nil, annotation: [:])
        XCTAssertEqual(atlas.textureSlot, 15)
        XCTAssertEqual(atlas.defaultTexture, SceneShadowAtlas.name)
        XCTAssertTrue(atlas.isEngineBound)
        let cookie = ShaderUniformDeclaration(type: "sampler2D", name: "g_TextureLightCookie", arrayCount: nil, annotation: [:])
        XCTAssertEqual(cookie.textureSlot, 14)
        XCTAssertEqual(cookie.defaultTexture, SceneLightCookie.name)
        let material = ShaderUniformDeclaration(type: "sampler2D", name: "g_Texture6", arrayCount: nil,
                                                annotation: ["default": "util/white"])
        XCTAssertEqual(material.textureSlot, 6)
        XCTAssertEqual(material.defaultTexture, "util/white")
        XCTAssertFalse(material.isEngineBound)
        let raw = ShaderUniformDeclaration(type: "sampler2D", name: "g_TextureShadowAtlasRaw", arrayCount: nil, annotation: [:])
        XCTAssertEqual(raw.textureSlot, 13)
        XCTAssertEqual(raw.defaultTexture, SceneShadowAtlas.name)
        let other = ShaderUniformDeclaration(type: "sampler2D", name: "g_TextureShadowAtlasDepth", arrayCount: nil, annotation: [:])
        XCTAssertNil(other.textureSlot)
        XCTAssertNil(other.defaultTexture)
    }

    func testLinkageBindsThemAtTheirSlots() {
        let vertex = "#version 450\nvoid main() { gl_Position = vec4(0.0); }\n"
        let fragment = "#version 450\nuniform sampler2D g_Texture0;\nuniform sampler2D g_TextureShadowAtlas;\n"
            + "uniform sampler2D g_TextureLightCookie;\nout vec4 out_FragColor;\n"
            + "void main() { out_FragColor = texture(g_Texture0, vec2(0.0)) + texture(g_TextureShadowAtlas, vec2(0.0))"
            + " + texture(g_TextureLightCookie, vec2(0.0)); }\n"
        let pair = HLSLLinkage.link(vertex: vertex, fragment: fragment)
        XCTAssertTrue(pair.fragment.contains("layout(binding = 15) uniform sampler2D g_TextureShadowAtlas;"))
        XCTAssertTrue(pair.fragment.contains("layout(binding = 14) uniform sampler2D g_TextureLightCookie;"))
        XCTAssertEqual(Set(pair.textureSlots), [0, 14, 15])
    }

    func testTexelBuiltinsFollowTheSlot() {
        XCTAssertEqual(BuiltinUniforms.Key("g_TextureShadowAtlasTexel"), .texture(slot: 15, suffix: "Texel"))
        XCTAssertEqual(BuiltinUniforms.Key("g_TextureLightCookieResolution"), .texture(slot: 14, suffix: "Resolution"))
        XCTAssertNil(BuiltinUniforms.Key("g_TextureShadowAtlasRaw"))
        XCTAssertNil(BuiltinUniforms.Key("g_TextureShadowAtlas"))
    }
}
