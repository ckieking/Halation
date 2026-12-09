import CoreGraphics
import Testing
#if SWIFT_PACKAGE
@testable import HalationFilterEngine
#else
@testable import Halation
#endif

@Suite("CameraProfile")
struct CameraProfileTests {
    @Test("First wave catalog contains 5 distinct cameras")
    func firstWaveCatalog() {
        #expect(CameraProfile.allProfiles.count == 5)
        let ids = Set(CameraProfile.allProfiles.map(\.id))
        #expect(ids.count == 5)
        #expect(CameraProfile.profile(for: .sx70).frameStyle == .polaroidClassic)
        #expect(CameraProfile.profile(for: .sx70).defaultAspectRatio == .ratio1x1)
        #expect(CameraProfile.profile(for: .h500).defaultAspectRatio == .ratio1x1)
    }

    @Test("HalationUniforms preserves custom per-camera halationTint")
    func customHalationTintPropagation() {
        let gr28 = CameraProfile.profile(for: .gr28)
        let stock = FilmStock.stock(for: gr28.filmStockID)
        let params = RenderParameters(
            filmStock: stock,
            halationTint: gr28.halationTint,
            frameStyle: gr28.frameStyle
        )
        let uniforms = HalationUniforms(parameters: params, imageWidth: 800, imageHeight: 1200)
        #expect(abs(uniforms.halationTint.z - gr28.halationTint.z) < 0.001)
    }

    @Test("PolaroidFrameRenderer adds classic instant borders with taller bottom chin")
    func polaroidFrameDimensions() throws {
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let ctx = try #require(CGContext(
            data: nil,
            width: 200,
            height: 200,
            bitsPerComponent: 8,
            bytesPerRow: 200 * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        let square = try #require(ctx.makeImage())
        let framed = try #require(PolaroidFrameRenderer.applyingClassicFrame(to: square))

        #expect(framed.width > 200)
        #expect(framed.height > framed.width)
    }
}
