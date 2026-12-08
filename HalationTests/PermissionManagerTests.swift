import CoreGraphics
import Foundation
import Testing
@testable import Halation

private final class MutableMockPermissionProvider: PermissionProviding, @unchecked Sendable {
    var initialCamera: CameraAccessState
    var initialPhoto: PhotoLibraryAccessState
    var requestedCamera: CameraAccessState
    var requestedPhoto: PhotoLibraryAccessState
    private(set) var cameraRequestCount = 0
    private(set) var photoRequestCount = 0

    init(
        initialCamera: CameraAccessState,
        initialPhoto: PhotoLibraryAccessState,
        requestedCamera: CameraAccessState,
        requestedPhoto: PhotoLibraryAccessState
    ) {
        self.initialCamera = initialCamera
        self.initialPhoto = initialPhoto
        self.requestedCamera = requestedCamera
        self.requestedPhoto = requestedPhoto
    }

    func currentCameraStatus() -> CameraAccessState { initialCamera }
    func currentPhotoStatus() -> PhotoLibraryAccessState { initialPhoto }

    func requestCameraAccess() async -> CameraAccessState {
        cameraRequestCount += 1
        return requestedCamera
    }

    func requestPhotoAccess() async -> PhotoLibraryAccessState {
        photoRequestCount += 1
        return requestedPhoto
    }
}

@Suite("PermissionManager")
struct PermissionManagerTests {
    @Test("Starts in needsOnboarding when permissions are not determined")
    @MainActor
    func needsOnboardingInitially() {
        let provider = MutableMockPermissionProvider(
            initialCamera: .notDetermined,
            initialPhoto: .notDetermined,
            requestedCamera: .authorized,
            requestedPhoto: .full
        )
        let manager = PermissionManager(provider: provider)
        #expect(manager.readiness == .needsOnboarding)
    }

    @Test("Transitions to readyFull when both camera and full photo library access are granted")
    @MainActor
    func transitionsToReadyFull() async {
        let provider = MutableMockPermissionProvider(
            initialCamera: .notDetermined,
            initialPhoto: .notDetermined,
            requestedCamera: .authorized,
            requestedPhoto: .full
        )
        let manager = PermissionManager(provider: provider)
        await manager.requestAllPermissions()

        #expect(manager.readiness == .readyFull)
        #expect(manager.photoState.canSavePhotos)
    }

    @Test("Transitions to readyLimited when user grants limited photo library access")
    @MainActor
    func transitionsToReadyLimited() async {
        let provider = MutableMockPermissionProvider(
            initialCamera: .notDetermined,
            initialPhoto: .notDetermined,
            requestedCamera: .authorized,
            requestedPhoto: .limited
        )
        let manager = PermissionManager(provider: provider)
        await manager.requestAllPermissions()

        #expect(manager.cameraState == .authorized)
        #expect(manager.photoState == .limited)
        #expect(manager.readiness == .readyLimited)
        #expect(manager.photoState.canSavePhotos)
    }

    @Test("Reports cameraBlocked when camera access is denied or restricted")
    @MainActor
    func cameraBlockedState() async {
        let provider = MutableMockPermissionProvider(
            initialCamera: .notDetermined,
            initialPhoto: .notDetermined,
            requestedCamera: .denied,
            requestedPhoto: .full
        )
        let manager = PermissionManager(provider: provider)
        await manager.requestAllPermissions()
        #expect(manager.readiness == .cameraBlocked)

        provider.initialCamera = .restricted
        manager.refresh()
        #expect(manager.readiness == .cameraBlocked)
    }

    @Test("Reports photosBlocked when camera is authorized but photos are denied")
    @MainActor
    func photosBlockedState() async {
        let provider = MutableMockPermissionProvider(
            initialCamera: .authorized,
            initialPhoto: .notDetermined,
            requestedCamera: .authorized,
            requestedPhoto: .denied
        )
        let manager = PermissionManager(provider: provider)
        await manager.requestAllPermissions()

        #expect(manager.readiness == .photosBlocked)
        #expect(!manager.photoState.canSavePhotos)
        #expect(provider.cameraRequestCount == 0)
        #expect(provider.photoRequestCount == 1)
    }

    @Test("PhotoLibraryService encodes CGImage into valid JPEG data")
    func encodesValidJPEGData() throws {
        var bytes = [UInt8](repeating: 180, count: 16 * 16 * 4)
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let ctx = try #require(CGContext(
            data: &bytes,
            width: 16,
            height: 16,
            bitsPerComponent: 8,
            bytesPerRow: 16 * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        let image = try #require(ctx.makeImage())

        let service = PhotoLibraryService()
        let jpeg = try service.encodeJPEGData(cgImage: image, orientation: .up)
        #expect(jpeg.count > 2)
        // JPEG SOI marker: 0xFF 0xD8
        #expect(jpeg[0] == 0xFF && jpeg[1] == 0xD8)
    }
}
