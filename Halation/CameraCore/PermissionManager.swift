import AVFoundation
import Foundation
import Observation
import Photos

public enum CameraAccessState: Equatable, Sendable {
    case notDetermined
    case authorized
    case denied
    case restricted

    init(avStatus: AVAuthorizationStatus) {
        switch avStatus {
        case .notDetermined: self = .notDetermined
        case .authorized: self = .authorized
        case .denied: self = .denied
        case .restricted: self = .restricted
        @unknown default: self = .denied
        }
    }
}

public enum PhotoLibraryAccessState: Equatable, Sendable {
    case notDetermined
    case full
    case limited
    case denied
    case restricted

    init(phStatus: PHAuthorizationStatus) {
        switch phStatus {
        case .notDetermined: self = .notDetermined
        case .authorized: self = .full
        case .limited: self = .limited
        case .denied: self = .denied
        case .restricted: self = .restricted
        @unknown default: self = .denied
        }
    }

    public var canSavePhotos: Bool {
        self == .full || self == .limited
    }
}

public enum AppPermissionReadiness: Equatable, Sendable {
    case needsOnboarding
    case readyFull
    case readyLimited
    case cameraBlocked
    case photosBlocked
}

public protocol PermissionProviding: Sendable {
    func currentCameraStatus() -> CameraAccessState
    func currentPhotoStatus() -> PhotoLibraryAccessState
    func requestCameraAccess() async -> CameraAccessState
    func requestPhotoAccess() async -> PhotoLibraryAccessState
}

public struct SystemPermissionProvider: PermissionProviding {
    public init() {}

    public func currentCameraStatus() -> CameraAccessState {
        CameraAccessState(avStatus: AVCaptureDevice.authorizationStatus(for: .video))
    }

    public func currentPhotoStatus() -> PhotoLibraryAccessState {
        PhotoLibraryAccessState(phStatus: PHPhotoLibrary.authorizationStatus(for: .readWrite))
    }

    public func requestCameraAccess() async -> CameraAccessState {
        let granted = await AVCaptureDevice.requestAccess(for: .video)
        return granted ? .authorized : currentCameraStatus()
    }

    public func requestPhotoAccess() async -> PhotoLibraryAccessState {
        let status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        return PhotoLibraryAccessState(phStatus: status)
    }
}

@MainActor
@Observable
public final class PermissionManager {
    public private(set) var cameraState: CameraAccessState
    public private(set) var photoState: PhotoLibraryAccessState
    private var isRequesting = false

    private let provider: any PermissionProviding

    public init(provider: any PermissionProviding = SystemPermissionProvider()) {
        self.provider = provider
        self.cameraState = provider.currentCameraStatus()
        self.photoState = provider.currentPhotoStatus()
    }

    public var readiness: AppPermissionReadiness {
        switch cameraState {
        case .notDetermined:
            return .needsOnboarding
        case .denied, .restricted:
            return .cameraBlocked
        case .authorized:
            switch photoState {
            case .notDetermined:
                return .needsOnboarding
            case .full:
                return .readyFull
            case .limited:
                return .readyLimited
            case .denied, .restricted:
                return .photosBlocked
            }
        }
    }

    public func refresh() {
        cameraState = provider.currentCameraStatus()
        photoState = provider.currentPhotoStatus()
    }

    public func requestAllPermissions() async {
        guard !isRequesting else { return }
        isRequesting = true
        defer { isRequesting = false }

        if cameraState == .notDetermined {
            cameraState = await provider.requestCameraAccess()
        } else {
            cameraState = provider.currentCameraStatus()
        }

        if cameraState == .authorized {
            if photoState == .notDetermined {
                photoState = await provider.requestPhotoAccess()
            } else {
                photoState = provider.currentPhotoStatus()
            }
        } else {
            photoState = provider.currentPhotoStatus()
        }
    }
}
