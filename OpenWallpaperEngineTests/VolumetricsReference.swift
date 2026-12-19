import simd
@testable import OpenWallpaperEngine

/// A CPU model of WE's volumetrics passes (docs/lighting-plan.md §2.8), to check the translated
/// shaders against: `volumetrics_front` along one pixel's ray, and the blur and combine.
enum VolumetricsReference {
    /// An RGBA float image, rows as stored (row 0 first).
    struct Image {
        var width: Int
        var height: Int
        var pixels: [SIMD4<Float>]

        init(width: Int, height: Int, pixel: (Int, Int) -> SIMD4<Float>) {
            self.width = width
            self.height = height
            pixels = (0..<(width * height)).map { pixel($0 % width, $0 / width) }
        }

        init(bytes: [UInt8], width: Int, height: Int) {
            self.init(width: width, height: height) { x, y in
                let i = (y * width + x) * 4
                return SIMD4(Float(bytes[i]), Float(bytes[i + 1]), Float(bytes[i + 2]), Float(bytes[i + 3])) / 255
            }
        }

        subscript(x: Int, y: Int) -> SIMD4<Float> {
            pixels[min(max(y, 0), height - 1) * width + min(max(x, 0), width - 1)]
        }

        /// Rounded to 8 bits, as an RGBA8 target stores it.
        var quantized: Image {
            var copy = self
            copy.pixels = pixels.map { (simd_clamp($0, .zero, SIMD4(repeating: 1)) * 255).rounded(.toNearestOrAwayFromZero) / 255 }
            return copy
        }

        var bytes: [UInt8] {
            var bytes: [UInt8] = []
            for pixel in pixels {
                for channel in 0..<4 { bytes.append(UInt8((min(max(pixel[channel], 0), 1) * 255).rounded())) }
            }
            return bytes
        }
    }

    // MARK: - Blur and combine

    /// `blur_k3` (`common_blur.h` `blur3`): 1/4, 1/2, 1/4 at ±1 texel, clamped at the edges, alpha 1.
    static func blur3(_ image: Image, vertical: Bool) -> Image {
        Image(width: image.width, height: image.height) { x, y in
            let (dx, dy) = vertical ? (0, 1) : (1, 0)
            let sum = image[x + dx, y + dy] * 0.25 + image[x, y] * 0.5 + image[x - dx, y - dy] * 0.25
            return SIMD4(sum.x, sum.y, sum.z, 1)
        }.quantized
    }

    /// `blur_k3` with `DEPTHAWARE` over a depth that is the same everywhere, so every depth weight
    /// is 1: the centre ×4, the edges ×2 and the corners ×1 at ±1 texel, clamped, over 16.
    static func blurDepthAware(_ image: Image) -> Image {
        Image(width: image.width, height: image.height) { x, y in
            var sum = image[x, y] * 4
            for (dx, dy) in [(-1, -1), (0, -1), (1, -1), (-1, 0), (1, 0), (-1, 1), (0, 1), (1, 1)] {
                sum += image[x + dx, y + dy] * (dx == 0 || dy == 0 ? 2 : 1)
            }
            return SIMD4(sum.x / 16, sum.y / 16, sum.z / 16, 1)
        }.quantized
    }

    /// How a finish blurs (`SceneVolumetricsPlan`).
    enum Blur { case none, acrossAndDown, depthAware }

    /// WE's finish: the blur, then `volumetrics_combine`. Build 27318331's combine (`composes`)
    /// lays `ComposeVolumetrics` of the buffer over the scene, translucent (its depth-aware
    /// upscale is the buffer itself when both are one size and the depth is even); earlier
    /// builds' added the buffer (`passthrough`, additive).
    static func finish(scene: Image, lightBuffer: Image, blur: Blur, composes: Bool) -> Image {
        var light = lightBuffer
        switch blur {
        case .none: break
        case .acrossAndDown: light = blur3(blur3(light, vertical: false), vertical: true)
        case .depthAware: light = blurDepthAware(light)
        }
        return Image(width: scene.width, height: scene.height) { x, y in
            let add = light[x, y]
            guard composes else {
                return simd_clamp(scene[x, y] + SIMD4(add.x * add.w, add.y * add.w, add.z * add.w, add.w), .zero, SIMD4(repeating: 1))
            }
            let energy = max(add.x, max(add.y, add.z))
            let opacity = 1 - exp(-energy)
            let color = SIMD3(add.x, add.y, add.z) / max(energy, 0.0001)
            let below = scene[x, y]
            let rgb = color * opacity + SIMD3(below.x, below.y, below.z) * (1 - opacity)
            return simd_clamp(SIMD4(rgb, below.w), .zero, SIMD4(repeating: 1))
        }.quantized
    }

    // MARK: - The ray march

    /// Where one light-buffer pixel's ray meets the volume: the near faces (the front pass's
    /// mesh) and the far ones (the back pass's), as clip depth; nil where it misses.
    struct Hit {
        var near: Float
        var far: Float
    }

    /// Rasterises `mesh` at WE clip-space point (`x`, `y`): the smallest and largest clip depth of
    /// the triangles covering it. `scale` is the front vertex shader's (0.99, 0.99, 1) for spots.
    static func depths(of mesh: SceneVolumeMesh, transform: simd_float4x4, x: Float, y: Float,
                       scale: SIMD3<Float> = SIMD3(repeating: 1)) -> (min: Float, max: Float)? {
        let projected = mesh.positions.map { position -> SIMD3<Float> in
            let clip = transform * SIMD4(position * scale, 1)
            return SIMD3(clip.x, clip.y, clip.z) / clip.w
        }
        var nearest = Float.infinity, farthest = -Float.infinity
        for triangle in stride(from: 0, to: mesh.indices.count, by: 3) {
            let a = projected[Int(mesh.indices[triangle])], b = projected[Int(mesh.indices[triangle + 1])]
            let c = projected[Int(mesh.indices[triangle + 2])]
            let area = (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)
            guard abs(area) > 1e-12 else { continue }
            let w0 = ((b.x - x) * (c.y - y) - (b.y - y) * (c.x - x)) / area
            let w1 = ((c.x - x) * (a.y - y) - (c.y - y) * (a.x - x)) / area
            let w2 = 1 - w0 - w1
            guard w0 >= 0, w1 >= 0, w2 >= 0 else { continue }
            let depth = w0 * a.z + w1 * b.z + w2 * c.z
            nearest = min(nearest, depth)
            farthest = max(farthest, depth)
        }
        return nearest.isFinite ? (nearest, farthest) : nil
    }

    /// `volumetricsfront.frag` for a light without a cookie or a shadow, at WE clip point (`x`,
    /// `y`), ray-marching from `near` to the nearer of `far` and the scene's depth (the far plane).
    /// Depth is reversed (`REVERSEDEPTH`): the far plane is 0, and nearer is greater.
    static func march(_ light: SceneVolumetricLight, point: Bool, viewProjection: simd_float4x4, x: Float, y: Float,
                      near: Float, far: Float, quality: Int, scatters: Bool = true,
                      fog: SceneFogSettings? = nil, eye: SIMD3<Float> = .zero) -> SIMD3<Float> {
        let sampleCount: Float = [1: 2, 2: 3, 3: 5, 4: 8][quality] ?? 2
        let inverse = viewProjection.inverse
        func world(_ depth: Float) -> SIMD3<Float> {
            let p = inverse * SIMD4(x, y, depth, 1)
            return SIMD3(p.x, p.y, p.z) / p.w
        }
        let spot = light.renderVars[1], origin = light.renderVars[2], forward = light.renderVars[3]
        let color = light.renderVars[4]
        var position = world(near)
        let end = world(max(0, far))
        let step = (end - position) / (sampleCount + 1)
        let invRadius = 1 / spot.x
        // Build 27318331 (`scatters`): the path through the volume in radii, halved for a point,
        // scatters `(1 − e^−thickness·path) / 4` (`common_volumetrics.h`); before, the intensity
        // grew with the path and the density scaled it by 1/10.
        var opticalDistance = simd_length(end - position) * invRadius
        if point { opticalDistance *= 0.5 }
        var factor: Float = 0
        for _ in 0..<Int(sampleCount) {
            position += step
            let delta = position - SIMD3(origin.x, origin.y, origin.z)
            let falloff = pow(simd_clamp(1 - simd_length(delta) * invRadius, 0, 1), color.w)
            var cone: Float = 1
            if !point {
                let cosine = simd_dot(simd_normalize(delta), SIMD3(forward.x, forward.y, forward.z))
                let t = simd_clamp((cosine - spot.z) / (spot.y - spot.z), 0, 1)
                cone = t * t * (3 - 2 * t)
            }
            var sample = falloff * cone
            if let fog, fog.distance || fog.height {
                // `common_fog.h`'s ApplyFogAlpha, which the shader multiplies into the sample it
                // was given: `shadowSample *= ApplyFogAlpha(shadowSample, …)`.
                func curve(_ state: Float, _ params: SIMD4<Float>) -> Float {
                    let t = simd_clamp(state, 0, 1)
                    return params.z + params.w * t * t
                }
                let distance = fog.distance
                    ? curve((simd_length(eye - position) - fog.distanceParams.x) / fog.distanceParams.y, fog.distanceParams) : 0
                let height = fog.height
                    ? curve((position.y - fog.heightParams.x) / fog.heightParams.y, fog.heightParams) : 0
                let fogFactor = simd_clamp(max(distance, height), 0, 1)
                sample *= sample * (1 - fogFactor * fogFactor)
            }
            factor += sample
        }
        factor /= sampleCount
        let rgb = SIMD3(color.x, color.y, color.z)
        guard scatters else { return origin.w * spot.w * opticalDistance * factor * rgb * 0.1 }
        let scattering = (1 - exp(-origin.w * opticalDistance)) * 0.25
        return scattering * spot.w * factor * rgb
    }
}
