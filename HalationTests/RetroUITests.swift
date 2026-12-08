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

    @Test("CameraBodyView mounts cleanly inside UIHostingController")
    @MainActor
    func cameraBodyViewMounts() {
        let host = UIHostingController(
            rootView: CameraBodyView {
                Color.black
            }
        )
        host.loadViewIfNeeded()
        #expect(host.view != nil)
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
