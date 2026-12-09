import CoreGraphics
import Foundation
import Observation
import SwiftUI

@MainActor
@Observable
public final class CameraCoordinator {
    public let permissionManager: PermissionManager
    public let cameraManager: CameraSessionManager
    public let photoLibraryService: PhotoLibraryService
    public let pipeline: HalationRenderPipeline?
    public let liveFrames = LiveFrameBufferBox()
    public let controlState: CameraControlState

    public private(set) var isCapturing = false
    public var lastErrorMessage: String?

    private let userDefaults: UserDefaults
    private var frameCounter: Float = 0
    private var isStartingSession = false

    private enum DefaultsKey {
        static let selectedCameraID = "io.halation.selectedCameraID"
        static let ratioRaw = "io.halation.ratioSetting"
        static let dateStamp = "io.halation.dateStampEnabled"
    }

    public init(
        permissionManager: PermissionManager = PermissionManager(),
        cameraManager: CameraSessionManager = CameraSessionManager(),
        photoLibraryService: PhotoLibraryService = PhotoLibraryService(),
        pipeline: HalationRenderPipeline? = try? HalationRenderPipeline(),
        userDefaults: UserDefaults = .standard
    ) {
        self.permissionManager = permissionManager
        self.cameraManager = cameraManager
        self.photoLibraryService = photoLibraryService
        self.pipeline = pipeline
        self.userDefaults = userDefaults

        let savedCameraRaw = userDefaults.string(forKey: DefaultsKey.selectedCameraID)
            ?? CameraProfileID.t2Titanium.rawValue
        let profileID = CameraProfileID(rawValue: savedCameraRaw) ?? .t2Titanium
        let profile = CameraProfile.profile(for: profileID)

        let defaultRatio = Self.retroRatio(from: profile.defaultAspectRatio)
        let savedRatio = (userDefaults.object(forKey: DefaultsKey.ratioRaw) as? Int)
            .flatMap(RetroRatioSetting.init(rawValue:)) ?? defaultRatio
        let savedDateStamp = userDefaults.object(forKey: DefaultsKey.dateStamp) as? Bool ?? true

        self.controlState = CameraControlState(
            selectedCameraID: profile.id.rawValue,
            selectedFilmID: profile.filmStockID.rawValue,
            flashSetting: .auto,
            ratioSetting: savedRatio,
            dateStampEnabled: savedDateStamp,
            showGrid: false,
            exposureEV: 0.0,
            exposureCount: 0,
            opticalConfig: Self.opticalConfig(from: profile.defaultOptical)
        )

        self.cameraManager.onVideoFrame = { [weak liveFrames] buffer in
            liveFrames?.update(buffer)
        }
    }

    public func startCameraIfAuthorized() async {
        guard !isStartingSession else { return }
        permissionManager.refresh()
        guard permissionManager.cameraState == .authorized else { return }

        isStartingSession = true
        lastErrorMessage = nil
        defer { isStartingSession = false }

        do {
            try await cameraManager.startSession()
        } catch {
            lastErrorMessage = error.localizedDescription
        }
    }

    public func stopCamera() {
        cameraManager.stopSession()
        liveFrames.clear()
    }

    public var shelfItems: [RetroCameraShelfItem] {
        CameraProfile.allProfiles.map { profile in
            RetroCameraShelfItem(
                id: profile.id.rawValue,
                name: profile.displayName,
                formatBadge: profile.formatBadge,
                lensBadge: profile.lensBadge,
                filmStockID: profile.filmStockID.rawValue,
                defaultRatio: Self.retroRatio(from: profile.defaultAspectRatio),
                topPlateColor: Color(
                    red: profile.theme.topPlateRed,
                    green: profile.theme.topPlateGreen,
                    blue: profile.theme.topPlateBlue
                ),
                accentColor: Color(
                    red: profile.theme.accentRed,
                    green: profile.theme.accentGreen,
                    blue: profile.theme.accentBlue
                ),
                defaultOptical: Self.opticalConfig(from: profile.defaultOptical)
            )
        }
    }

    public func selectCamera(_ item: RetroCameraShelfItem) {
        controlState.applyCamera(item)
        persistPreferences()
    }

    public func persistPreferences() {
        userDefaults.set(controlState.selectedCameraID, forKey: DefaultsKey.selectedCameraID)
        userDefaults.set(controlState.ratioSetting.rawValue, forKey: DefaultsKey.ratioRaw)
        userDefaults.set(controlState.dateStampEnabled, forKey: DefaultsKey.dateStamp)
    }

    public func captureAndSave() async {
        guard !isCapturing else { return }
        isCapturing = true
        lastErrorMessage = nil
        defer { isCapturing = false }

        persistPreferences()
        let snapshot = currentRenderParameters(incrementSeed: true)
        let flashMode = Self.cameraFlashMode(from: controlState.flashSetting)
        let activePipeline = self.pipeline

        do {
            let rawCGImage = try await cameraManager.capturePhoto(flashMode: flashMode)
            let processed = try await Task.detached(priority: .userInitiated) { () throws -> CGImage in
                let cropped = Self.cropToAspectRatio(rawCGImage, aspectRatio: snapshot.aspectRatio) ?? rawCGImage
                if let activePipeline {
                    return try activePipeline.render(cgImage: cropped, parameters: snapshot)
                }
                return cropped
            }.value

            if permissionManager.photoState.canSavePhotos {
                _ = try await photoLibraryService.saveProcessedImage(processed)
            }
        } catch {
            lastErrorMessage = error.localizedDescription
        }
    }

    public func currentRenderParameters(incrementSeed: Bool = false) -> RenderParameters {
        if incrementSeed {
            frameCounter += 1.0
        }
        return Self.makeRenderParameters(from: controlState, frameSeed: frameCounter)
    }

    public static func makeRenderParameters(
        from state: CameraControlState,
        frameSeed: Float
    ) -> RenderParameters {
        let profileID = CameraProfileID(rawValue: state.selectedCameraID) ?? .t2Titanium
        let profile = CameraProfile.profile(for: profileID)
        let stock = FilmStock.stock(for: profile.filmStockID)
        let config = state.opticalConfig

        let leakMode: LeakMode = switch config.leakOption {
        case .off: .off
        case .subtle: .subtle
        case .random: .random
        }

        let optical = OpticalParameters(
            halationIntensity: Float(config.halationIntensity),
            halationThreshold: profile.defaultOptical.halationThreshold,
            halationRadius: Float(config.halationRadius),
            grainAmount: Float(config.grainAmount),
            grainSize: Float(config.grainSize),
            vignetteAmount: Float(config.vignetteAmount),
            chromaticAberration: Float(config.chromaticAberration),
            leakMode: leakMode,
            leakSeed: frameSeed * 0.37,
            lutStrength: profile.defaultOptical.lutStrength
        )

        let aspect: AspectRatioPreset = switch state.ratioSetting {
        case .ratio3x2: .ratio3x2
        case .ratio4x3: .ratio4x3
        case .ratio1x1: .ratio1x1
        case .ratio16x9: .ratio16x9
        }

        return RenderParameters(
            filmStock: stock,
            exposureEV: Float(state.exposureEV),
            aspectRatio: aspect,
            dateStampEnabled: state.dateStampEnabled,
            opticalOverride: optical,
            halationTint: profile.halationTint,
            frameStyle: profile.frameStyle,
            frameSeed: frameSeed
        )
    }

    nonisolated public static func cropToAspectRatio(
        _ image: CGImage,
        aspectRatio: AspectRatioPreset
    ) -> CGImage? {
        let w = CGFloat(image.width)
        let h = CGFloat(image.height)
        guard w > 0, h > 0 else { return nil }

        let targetPortraitRatio = CGFloat(aspectRatio.portraitRatio)
        let targetRatio = (w >= h) ? (1.0 / targetPortraitRatio) : targetPortraitRatio
        let currentRatio = w / h

        if abs(currentRatio - targetRatio) < 0.005 {
            return image
        }

        let cropRect: CGRect
        if currentRatio > targetRatio {
            let newW = min(w, (h * targetRatio).rounded())
            let originX = max(0, ((w - newW) * 0.5).rounded())
            cropRect = CGRect(x: originX, y: 0, width: min(newW, w - originX), height: h)
        } else {
            let newH = min(h, (w / targetRatio).rounded())
            let originY = max(0, ((h - newH) * 0.5).rounded())
            cropRect = CGRect(x: 0, y: originY, width: w, height: min(newH, h - originY))
        }
        return image.cropping(to: cropRect)
    }

    private static func retroRatio(from preset: AspectRatioPreset) -> RetroRatioSetting {
        switch preset {
        case .ratio3x2: return .ratio3x2
        case .ratio4x3: return .ratio4x3
        case .ratio1x1: return .ratio1x1
        case .ratio16x9: return .ratio16x9
        }
    }

    private static func opticalConfig(from optical: OpticalParameters) -> RetroOpticalConfig {
        let leak: RetroLeakOption = switch optical.leakMode {
        case .off: .off
        case .subtle: .subtle
        case .random: .random
        }
        return RetroOpticalConfig(
            halationIntensity: Double(optical.halationIntensity),
            halationRadius: Double(optical.halationRadius),
            grainAmount: Double(optical.grainAmount),
            grainSize: Double(optical.grainSize),
            vignetteAmount: Double(optical.vignetteAmount),
            chromaticAberration: Double(optical.chromaticAberration),
            leakOption: leak
        )
    }

    private static func cameraFlashMode(from setting: RetroFlashSetting) -> CameraFlashMode {
        switch setting {
        case .auto: return .auto
        case .on: return .on
        case .off: return .off
        }
    }
}
