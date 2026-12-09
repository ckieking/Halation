import SwiftUI
import Testing
import UIKit
@testable import Halation

@Suite("RetroUI")
struct RetroUITests {
    @Test("Default camera shelf contains 5 cameras matching first-wave catalog")
    func defaultCameraShelfCount() {
        #expect(RetroCameraShelfItem.defaults.count == 5)
        #expect(RetroCameraShelfItem.defaults.first?.id == "t2_titanium")
    }

    @Test("CameraControlState.applyCamera syncs film, ratio, and default optical config")
    @MainActor
    func applyCameraUpdatesState() throws {
        let state = CameraControlState()
        let sx70 = try #require(RetroCameraShelfItem.defaults.last)
        state.applyCamera(sx70)

        #expect(state.selectedCameraID == "sx70")
        #expect(state.selectedFilmID == "daylight_400")
        #expect(state.ratioSetting == .ratio1x1)
        #expect(state.opticalConfig == sx70.defaultOptical)
    }

    @Test("CameraBodyView handles empty cameraShelfItems gracefully without crashing")
    @MainActor
    func cameraBodyHandlesEmptyCameras() {
        let host = UIHostingController(
            rootView: CameraBodyView(cameraShelfItems: []) {
                Color.black
            }
        )
        host.loadViewIfNeeded()
        #expect(host.view != nil)
    }

    @Test("CameraShelfView mounts cleanly inside UIHostingController")
    @MainActor
    func cameraShelfMounts() {
        let host = UIHostingController(
            rootView: CameraShelfView(
                selectedCameraID: .constant("t2_titanium"),
                opticalConfig: .constant(RetroOpticalConfig()),
                onSelectCamera: { _ in }
            )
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
