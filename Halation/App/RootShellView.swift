import SwiftUI

/// Root container routing between permission onboarding, live retro camera view, and gallery sheet.
struct RootShellView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var coordinator = CameraCoordinator()
    @State private var showGallery = false

    var body: some View {
        Group {
            switch coordinator.permissionManager.readiness {
            case .readyFull, .readyLimited:
                CameraBodyView(
                    controlState: coordinator.controlState,
                    cameraShelfItems: coordinator.shelfItems,
                    onCapture: { _ in
                        Task {
                            await coordinator.captureAndSave()
                        }
                    },
                    onOpenGallery: {
                        showGallery = true
                    },
                    onSelectCamera: { item in
                        coordinator.selectCamera(item)
                    },
                    onTapFocus: { normalizedPoint in
                        coordinator.cameraManager.focusAndExpose(at: normalizedPoint)
                    }
                ) {
                    MetalViewfinderView(
                        pipeline: coordinator.pipeline,
                        frameSource: coordinator.liveFrames,
                        parametersProvider: { [coordinator] in
                            coordinator.currentRenderParameters()
                        }
                    )
                }
                .task {
                    await coordinator.startCameraIfAuthorized()
                }
                .onDisappear {
                    coordinator.stopCamera()
                }
                .sheet(isPresented: $showGallery) {
                    GalleryView(
                        photoLibraryService: coordinator.photoLibraryService,
                        isLimitedAccess: coordinator.permissionManager.readiness == .readyLimited
                    )
                }

            case .needsOnboarding, .cameraBlocked, .photosBlocked:
                PermissionGateView(
                    readiness: coordinator.permissionManager.readiness,
                    onRequestAccess: {
                        Task {
                            await coordinator.permissionManager.requestAllPermissions()
                        }
                    }
                )
                .onAppear {
                    showGallery = false
                }
            }
        }
        .alert("Notice", isPresented: Binding(
            get: { coordinator.lastErrorMessage != nil },
            set: { if !$0 { coordinator.lastErrorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {
                coordinator.lastErrorMessage = nil
            }
        } message: {
            Text(coordinator.lastErrorMessage ?? "")
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                coordinator.permissionManager.refresh()
                Task {
                    await coordinator.startCameraIfAuthorized()
                }
            } else if newPhase == .background {
                coordinator.stopCamera()
            }
        }
    }
}
