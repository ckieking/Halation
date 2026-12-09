import CoreGraphics
import Foundation
import Testing
@testable import Halation

@Suite("CameraCoordinator")
struct CameraCoordinatorTests {
    @Test("AppVersion reports 0.1.0 Beta")
    func appVersionDisplay() {
        #expect(AppVersion.displayString == "0.1.0 Beta")
    }

    @Test("Maps CameraControlState into RenderParameters accurately")
    @MainActor
    func mapsControlStateToRenderParameters() {
        let state = CameraControlState(
            selectedCameraID: CameraProfileID.sx70.rawValue,
            selectedFilmID: FilmStockID.daylight400.rawValue,
            flashSetting: .on,
            ratioSetting: .ratio1x1,
            dateStampEnabled: false,
            showGrid: true,
            exposureEV: -1.0,
            exposureCount: 5,
            opticalConfig: RetroOpticalConfig(
                halationIntensity: 0.7,
                halationRadius: 0.03,
                grainAmount: 0.4,
                grainSize: 1.5,
                vignetteAmount: 0.2,
                chromaticAberration: 0.1,
                leakOption: .subtle
            )
        )

        let params = CameraCoordinator.makeRenderParameters(from: state, frameSeed: 3.0)
        #expect(params.filmStock.id == .daylight400)
        #expect(params.frameStyle == .polaroidClassic)
        #expect(params.aspectRatio == .ratio1x1)
        #expect(params.exposureEV == -1.0)
        #expect(!params.dateStampEnabled)
        #expect(params.optical.leakMode == .subtle)
        #expect(abs(params.optical.halationIntensity - 0.7) < 0.001)
    }

    @Test("Crops portrait CGImage cleanly to target 1:1 and 16:9 aspect ratios")
    func cropsImageToTargetAspectRatio() throws {
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let ctx = try #require(CGContext(
            data: nil,
            width: 300,
            height: 400,
            bitsPerComponent: 8,
            bytesPerRow: 300 * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        let image = try #require(ctx.makeImage())

        let square = try #require(CameraCoordinator.cropToAspectRatio(image, aspectRatio: .ratio1x1))
        #expect(square.width == 300)
        #expect(square.height == 300)

        let wide = try #require(CameraCoordinator.cropToAspectRatio(image, aspectRatio: .ratio16x9))
        #expect(wide.height == 400)
        #expect(wide.width == 225)
    }
}
