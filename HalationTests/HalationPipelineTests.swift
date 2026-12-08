import CoreGraphics
import Foundation
import Metal
import Testing
@testable import Halation

@Suite("HalationRenderPipeline")
struct HalationPipelineTests {
    private func makeHighlightTestImage(width: Int = 128, height: Int = 128) throws -> CGImage {
        let bytesPerRow = width * 4
        var pixels = [UInt8](repeating: 0, count: height * bytesPerRow)

        // Set alpha = 255 everywhere, and place a bright white square at center.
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

    private func pixelRGBA(in image: CGImage, x: Int, y: Int) throws -> (r: UInt8, g: UInt8, b: UInt8, a: UInt8) {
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

        let idx = y * bytesPerRow + x * 4
        return (pixels[idx], pixels[idx + 1], pixels[idx + 2], pixels[idx + 3])
    }

    @Test("Halation glow bleeds red-orange halo around pure white highlight")
    func halationProducesWarmGlowAroundHighlight() throws {
        guard let device = MTLCreateSystemDefaultDevice() else {
            return
        }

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
        // Sample pixel just outside the [52, 76) highlight square.
        let halo = try pixelRGBA(in: output, x: 49, y: 64)
        #expect(halo.r > 20)
        #expect(halo.r > halo.b)
    }

    @Test("Mono 400 preset produces neutral grayscale output without color cast")
    func monoStockProducesNeutralOutput() throws {
        guard let device = MTLCreateSystemDefaultDevice() else {
            return
        }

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
        let center = try pixelRGBA(in: output, x: 64, y: 64)
        #expect(abs(Int(center.r) - Int(center.g)) <= 2)
        #expect(abs(Int(center.g) - Int(center.b)) <= 2)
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

        // Scan bottom-right quadrant for warm orange-red pixels written by the stamp.
        var foundWarmPixel = false
        for y in 140..<178 {
            for x in 140..<238 {
                let p = try pixelRGBA(in: stamped, x: x, y: y)
                if p.r > 80 && p.r > p.b + 30 {
                    foundWarmPixel = true
                    break
                }
            }
            if foundWarmPixel { break }
        }
        #expect(foundWarmPixel)
    }
}
