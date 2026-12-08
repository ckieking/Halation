import SwiftUI
import Testing
import UIKit
@testable import Halation

@Suite("RetroUI")
struct RetroUITests {
    @Test("Default film preset catalog contains 4 stocks")
    func defaultFilmPresetsCount() {
        #expect(RetroFilmPresetItem.defaults.count == 4)
        #expect(RetroFilmPresetItem.defaults.first?.id == "cine_800t")
    }

    @Test("CameraBodyView handles empty filmPresets gracefully without crashing")
    @MainActor
    func cameraBodyHandlesEmptyPresets() {
        let host = UIHostingController(
            rootView: CameraBodyView(filmPresets: []) {
                Color.black
            }
        )
        host.loadViewIfNeeded()
        #expect(host.view != nil)
    }

    @Test("ExposureDialControl steps within [-2.0, 2.0] bounds")
    @MainActor
    func exposureDialBounds() {
        #expect(ExposureDialControl.steppedValue(from: -2.0, delta: -1) == -2.0)
        #expect(ExposureDialControl.steppedValue(from: 2.0, delta: 1) == 2.0)
        #expect(ExposureDialControl.steppedValue(from: 0.0, delta: 1) == 0.5)
        #expect(ExposureDialControl.formattedEV(0.0) == "0.0 EV")
        #expect(ExposureDialControl.formattedEV(0.5) == "+0.5 EV")
    }

    @Test("OpticalDrawerView mounts cleanly inside UIHostingController")
    @MainActor
    func opticalDrawerMounts() {
        let config = RetroOpticalConfig()
        let host = UIHostingController(
            rootView: OpticalDrawerView(
                config: .constant(config),
                onReset: {},
                onClose: {}
            )
        )
        host.loadViewIfNeeded()
        #expect(host.view != nil)
    }
}
