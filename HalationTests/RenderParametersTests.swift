import Testing
#if canImport(Halation)
@testable import Halation
#else
@testable import HalationFilterEngine
#endif

@Suite("RenderParameters")
struct RenderParametersTests {
    @Test("Exposure EV clamps within [-2.0, 2.0]")
    func clampsExposureEV() {
        let stock = FilmStock.stock(for: .cine800T)
        let low = RenderParameters(filmStock: stock, exposureEV: -5.0)
        let high = RenderParameters(filmStock: stock, exposureEV: 4.5)

        #expect(low.exposureEV == -2.0)
        #expect(high.exposureEV == 2.0)
    }

    @Test("Resetting optical parameters restores stock defaults")
    func resetsOpticalDefaults() {
        let stock = FilmStock.stock(for: .daylight400)
        let custom = OpticalParameters(
            halationIntensity: 1.4,
            grainAmount: 0.9,
            leakMode: .random
        )
        let modified = RenderParameters(filmStock: stock, opticalOverride: custom)
        #expect(modified.optical == custom)

        let restored = modified.resettingOpticalToStockDefault()
        #expect(restored.optical == stock.defaultOptical)
    }

    @Test("Uniforms compute positive blur step proportional to short edge")
    func uniformsBlurStepScaling() {
        let stock = FilmStock.stock(for: .cine800T)
        let params = RenderParameters(filmStock: stock)
        let small = HalationUniforms(parameters: params, imageWidth: 320, imageHeight: 240)
        let large = HalationUniforms(parameters: params, imageWidth: 1600, imageHeight: 1200)

        #expect(large.blurStepPixels > small.blurStepPixels)
    }
}
