import Testing
@testable import Halation

private struct MockPermissionProvider: PermissionProviding {
    let initialCamera: CameraAccessState
    let initialPhoto: PhotoLibraryAccessState
    let requestedCamera: CameraAccessState
    let requestedPhoto: PhotoLibraryAccessState

    func currentCameraStatus() -> CameraAccessState { initialCamera }
    func currentPhotoStatus() -> PhotoLibraryAccessState { initialPhoto }
    func requestCameraAccess() async -> CameraAccessState { requestedCamera }
    func requestPhotoAccess() async -> PhotoLibraryAccessState { requestedPhoto }
}

@Suite("PermissionManager")
struct PermissionManagerTests {
    @Test("Starts in needsOnboarding when permissions are not determined")
    @MainActor
    func needsOnboardingInitially() {
        let provider = MockPermissionProvider(
            initialCamera: .notDetermined,
            initialPhoto: .notDetermined,
            requestedCamera: .authorized,
            requestedPhoto: .full
        )
        let manager = PermissionManager(provider: provider)
        #expect(manager.readiness == .needsOnboarding)
    }

    @Test("Transitions to readyLimited when user grants limited photo library access")
    @MainActor
    func transitionsToReadyLimited() async {
        let provider = MockPermissionProvider(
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

    @Test("Reports cameraBlocked when camera access is denied")
    @MainActor
    func cameraBlockedState() async {
        let provider = MockPermissionProvider(
            initialCamera: .notDetermined,
            initialPhoto: .notDetermined,
            requestedCamera: .denied,
            requestedPhoto: .full
        )
        let manager = PermissionManager(provider: provider)
        await manager.requestAllPermissions()

        #expect(manager.readiness == .cameraBlocked)
    }

    @Test("Reports photosBlocked when camera is authorized but photos are denied")
    @MainActor
    func photosBlockedState() async {
        let provider = MockPermissionProvider(
            initialCamera: .authorized,
            initialPhoto: .notDetermined,
            requestedCamera: .authorized,
            requestedPhoto: .denied
        )
        let manager = PermissionManager(provider: provider)
        await manager.requestAllPermissions()

        #expect(manager.readiness == .photosBlocked)
    }
}
