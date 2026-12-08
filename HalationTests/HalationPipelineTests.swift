import CoreGraphics
import Foundation
import Metal
import Testing
#if canImport(Halation)
@testable import Halation
#else
@testable import HalationFilterEngine
#endif

@Suite("HalationRenderPipeline")
struct HalationPipelineTests {
    private func makeHighlightTestImage(width: Int = 128, height: Int = 128) throws -> CGImage {
        let bytesPerRow = width * 4
        var pixels = [UInt8](repeating: 0, count: height * bytesPerRow)

        for y in 0..<height {
            for x in 0..<width {
                let idx = y * bytesPerRow + x * 4
                let inCenter = (x >= 52 && x < 76 && y >= 52 && y < 76)
                let val: UInt8 = inCenter ? 255 : 0
                pixels[idx] = val
                pixels[idx + 1] = val
                pixels[idx + 2] = val
                pixels[idx + 3] = 255
            }
        }

        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let ctx = try #require(CGContext(
            data: &pixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        return try #require(ctx.makeImage())
    }

    private func decodeRGBABytes(from image: CGImage) throws -> [UInt8] {
        let width = image.width
        let height = image.height
        let bytesPerRow = width * 4
        var pixels = [UInt8](repeating: 0, count: height * bytesPerRow)
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let ctx = try #require(CGContext(
            data: &pixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return pixels
    }

    @Test(
        "Halation glow bleeds red-orange halo around pure white highlight",
        .enabled(if: MTLCreateSystemDefaultDevice() != nil)
    )
    func halationProducesWarmGlowAroundHighlight() throws {
        let device = try #require(MTLCreateSystemDefaultDevice())
        let pipeline = try HalationRenderPipeline(device: device)
        let input = try makeHighlightTestImage()
        let stock = FilmStock.stock(for: .cine800T)
        let optical = OpticalParameters(
            halationIntensity: 1.2,
            halationThreshold: 0.5,
            halationRadius: 0.05,
            grainAmount: 0.0,
            vignetteAmount: 0.0,
            chromaticAberration: 0.0,
            leakMode: .off,
            lutStrength: 0.0
        )
        let params = RenderParameters(
            filmStock: stock,
            dateStampEnabled: false,
            opticalOverride: optical
        )

        let output = try pipeline.render(cgImage: input, parameters: params)
        let pixels = try decodeRGBABytes(from: output)
        let idx = 64 * (output.width * 4) + 49 * 4
        let r = pixels[idx]
        let b = pixels[idx + 2]
        #expect(r > 20)
        #expect(r > b)
    }

    @Test(
        "Mono 400 preset produces neutral grayscale output without color cast",
        .enabled(if: MTLCreateSystemDefaultDevice() != nil)
    )
    func monoStockProducesNeutralOutput() throws {
        let device = try #require(MTLCreateSystemDefaultDevice())
        let pipeline = try HalationRenderPipeline(device: device)
        let input = try makeHighlightTestImage()
        let stock = FilmStock.stock(for: .mono400)
        let optical = OpticalParameters(
            halationIntensity: 0.0,
            grainAmount: 0.0,
            vignetteAmount: 0.0,
            chromaticAberration: 0.0,
            leakMode: .off,
            lutStrength: 1.0
        )
        let params = RenderParameters(
            filmStock: stock,
            dateStampEnabled: false,
            opticalOverride: optical
        )

        let output = try pipeline.render(cgImage: input, parameters: params)
        let pixels = try decodeRGBABytes(from: output)
        let idx = 64 * (output.width * 4) + 64 * 4
        let r = Int(pixels[idx])
        let g = Int(pixels[idx + 1])
        let b = Int(pixels[idx + 2])
        #expect(abs(r - g) <= 2)
        #expect(abs(g - b) <= 2)
    }

    @Test("DateStampRenderer formats and draws warm amber stamp in bottom-right corner")
    func dateStampRendersWarmPixels() throws {
        let formatted = DateStampRenderer.formattedDateString(
            from: Date(timeIntervalSince1970: 1_765_152_000)
        )
        #expect(formatted.hasPrefix("'"))
        #expect(formatted.count == 9)

        let input = try makeHighlightTestImage(width: 240, height: 180)
        let stamped = try #require(DateStampRenderer.applyingDateStamp(to: input))
        let pixels = try decodeRGBABytes(from: stamped)
        let stride = stamped.width * 4

        var foundWarmPixel = false
        for y in 140..<178 where !foundWarmPixel {
            for x in 140..<238 {
                let idx = y * stride + x * 4
                let r = pixels[idx]
                let b = pixels[idx + 2]
                if r > 80 && r > b + 30 {
                    foundWarmPixel = true
                    break
                }
            }
        }
        #expect(foundWarmPixel)
    }
}
