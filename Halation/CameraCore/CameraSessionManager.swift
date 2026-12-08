import AVFoundation
import CoreGraphics
import CoreImage
import CoreVideo
import Foundation

public enum CameraFlashMode: String, CaseIterable, Sendable {
    case auto
    case on
    case off

    var avFlashMode: AVCaptureDevice.FlashMode {
        switch self {
        case .auto: return .auto
        case .on: return .on
        case .off: return .off
        }
    }
}

public struct CameraLensOption: Equatable, Identifiable, Sendable {
    public let id: String
    public let label: String
    public let deviceType: AVCaptureDevice.DeviceType
    public let zoomFactorLabel: String

    public init(id: String, label: String, deviceType: AVCaptureDevice.DeviceType, zoomFactorLabel: String) {
        self.id = id
        self.label = label
        self.deviceType = deviceType
        self.zoomFactorLabel = zoomFactorLabel
    }
}

public enum CameraSessionError: Error, Sendable {
    case cameraUnavailable
    case configurationFailed
    case sessionNotRunning
    case unsupportedPhotoFormat
    case invalidPhotoBuffer
}

/// Manages AVFoundation camera capture, live BGRA preview frames, and full-resolution photo capture.
public final class CameraSessionManager: NSObject, @unchecked Sendable {
    private let session = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "io.halation.camera.session")
    private let videoOutputQueue = DispatchQueue(label: "io.halation.camera.video")
    private let ciContext = CIContext()

    private var videoInput: AVCaptureDeviceInput?
    private let videoOutput = AVCaptureVideoDataOutput()
    private let photoOutput = AVCapturePhotoOutput()

    private let lock = NSLock()
    private var isConfigured = false
    private var _onVideoFrame: (@Sendable (CVPixelBuffer) -> Void)?
    private var photoContinuations: [Int64: CheckedContinuation<CGImage, Error>] = [:]

    public var onVideoFrame: (@Sendable (CVPixelBuffer) -> Void)? {
        get { lock.withLock { _onVideoFrame } }
        set { lock.withLock { _onVideoFrame = newValue } }
    }

    public override init() {
        super.init()
    }

    public func discoverAvailableLenses() -> [CameraLensOption] {
        let discovery = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.builtInUltraWideCamera, .builtInWideAngleCamera, .builtInTelephotoCamera],
            mediaType: .video,
            position: .back
        )
        return discovery.devices.map { device in
            let zoomLabel: String
            switch device.deviceType {
            case .builtInUltraWideCamera: zoomLabel = "0.5x"
            case .builtInWideAngleCamera: zoomLabel = "1x"
            case .builtInTelephotoCamera: zoomLabel = "2x"
            default: zoomLabel = "1x"
            }
            return CameraLensOption(
                id: device.uniqueID,
                label: device.localizedName,
                deviceType: device.deviceType,
                zoomFactorLabel: zoomLabel
            )
        }
    }

    public func startSession() async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            sessionQueue.async { [weak self] in
                guard let self else {
                    continuation.resume(throwing: CameraSessionError.configurationFailed)
                    return
                }
                do {
                    try self.configureIfNeededLocked(initialDevice: nil)
                    if !self.session.isRunning {
                        self.session.startRunning()
                    }
                    continuation.resume()
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    public func stopSession() {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            if self.session.isRunning {
                self.session.stopRunning()
            }
        }
    }

    public func switchLens(to lens: CameraLensOption) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            sessionQueue.async { [weak self] in
                guard let self else {
                    continuation.resume(throwing: CameraSessionError.configurationFailed)
                    return
                }
                guard let targetDevice = AVCaptureDevice(uniqueID: lens.id) else {
                    continuation.resume(throwing: CameraSessionError.cameraUnavailable)
                    return
                }

                if !self.isConfigured {
                    do {
                        try self.configureIfNeededLocked(initialDevice: targetDevice)
                        continuation.resume()
                    } catch {
                        continuation.resume(throwing: error)
                    }
                    return
                }

                let newInput: AVCaptureDeviceInput
                do {
                    newInput = try AVCaptureDeviceInput(device: targetDevice)
                } catch {
                    continuation.resume(throwing: error)
                    return
                }

                var switched = false
                self.session.beginConfiguration()
                let previousInput = self.videoInput
                if let previousInput {
                    self.session.removeInput(previousInput)
                }

                if self.session.canAddInput(newInput) {
                    self.session.addInput(newInput)
                    self.videoInput = newInput
                    self.applyPortraitRotation(to: self.videoOutput.connection(with: .video))
                    self.applyPortraitRotation(to: self.photoOutput.connection(with: .video))
                    switched = true
                } else if let previousInput, self.session.canAddInput(previousInput) {
                    self.session.addInput(previousInput)
                } else {
                    self.videoInput = nil
                }
                self.session.commitConfiguration()

                if switched {
                    continuation.resume()
                } else {
                    continuation.resume(throwing: CameraSessionError.configurationFailed)
                }
            }
        }
    }

    public func focusAndExpose(at normalizedPoint: CGPoint) {
        sessionQueue.async { [weak self] in
            guard let device = self?.videoInput?.device else { return }
            let clamped = CGPoint(
                x: min(max(normalizedPoint.x, 0.0), 1.0),
                y: min(max(normalizedPoint.y, 0.0), 1.0)
            )
            do {
                try device.lockForConfiguration()
                defer { device.unlockForConfiguration() }

                if device.isFocusPointOfInterestSupported, device.isFocusModeSupported(.continuousAutoFocus) {
                    device.focusPointOfInterest = clamped
                    device.focusMode = .continuousAutoFocus
                }
                if device.isExposurePointOfInterestSupported, device.isExposureModeSupported(.continuousAutoExposure) {
                    device.exposurePointOfInterest = clamped
                    device.exposureMode = .continuousAutoExposure
                }
            } catch {
                // Ignore transient configuration lock failures during rapid taps.
            }
        }
    }

    public func capturePhoto(flashMode: CameraFlashMode) async throws -> CGImage {
        try await withCheckedThrowingContinuation { continuation in
            sessionQueue.async { [weak self] in
                guard let self else {
                    continuation.resume(throwing: CameraSessionError.configurationFailed)
                    return
                }

                guard self.isConfigured,
                      self.session.isRunning,
                      self.photoOutput.connection(with: .video)?.isActive == true else {
                    continuation.resume(throwing: CameraSessionError.sessionNotRunning)
                    return
                }

                let bgraFormat = kCVPixelFormatType_32BGRA
                guard self.photoOutput.availablePhotoPixelFormatTypes.contains(bgraFormat) else {
                    continuation.resume(throwing: CameraSessionError.unsupportedPhotoFormat)
                    return
                }

                let settings = AVCapturePhotoSettings(format: [
                    kCVPixelBufferPixelFormatTypeKey as String: Int(bgraFormat)
                ])
                if self.photoOutput.supportedFlashModes.contains(flashMode.avFlashMode) {
                    settings.flashMode = flashMode.avFlashMode
                }

                let captureID = settings.uniqueID
                self.lock.withLock {
                    self.photoContinuations[captureID] = continuation
                }

                self.photoOutput.capturePhoto(with: settings, delegate: self)
            }
        }
    }

    private func configureIfNeededLocked(initialDevice: AVCaptureDevice?) throws {
        if isConfigured { return }

        let targetDevice = initialDevice
            ?? AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
            ?? AVCaptureDevice.default(for: .video)
        guard let device = targetDevice else {
            throw CameraSessionError.cameraUnavailable
        }

        let input = try AVCaptureDeviceInput(device: device)

        session.beginConfiguration()
        var addedInput = false
        var addedVideoOutput = false
        var addedPhotoOutput = false
        var committed = false
        defer {
            if !committed {
                if addedPhotoOutput { session.removeOutput(photoOutput) }
                if addedVideoOutput { session.removeOutput(videoOutput) }
                if addedInput {
                    session.removeInput(input)
                    self.videoInput = nil
                }
                session.commitConfiguration()
            }
        }

        session.sessionPreset = .photo

        guard session.canAddInput(input) else {
            throw CameraSessionError.configurationFailed
        }
        session.addInput(input)
        self.videoInput = input
        addedInput = true

        videoOutput.videoSettings = [
            kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32BGRA)
        ]
        videoOutput.alwaysDiscardsLateVideoFrames = true
        videoOutput.setSampleBufferDelegate(self, queue: videoOutputQueue)

        guard session.canAddOutput(videoOutput) else {
            throw CameraSessionError.configurationFailed
        }
        session.addOutput(videoOutput)
        addedVideoOutput = true
        applyPortraitRotation(to: videoOutput.connection(with: .video))

        guard session.canAddOutput(photoOutput) else {
            throw CameraSessionError.configurationFailed
        }
        session.addOutput(photoOutput)
        addedPhotoOutput = true
        applyPortraitRotation(to: photoOutput.connection(with: .video))

        session.commitConfiguration()
        committed = true
        isConfigured = true
    }

    private func applyPortraitRotation(to connection: AVCaptureConnection?) {
        guard let connection else { return }
        if connection.isVideoRotationAngleSupported(90) {
            connection.videoRotationAngle = 90
        }
    }
}

extension CameraSessionManager: AVCaptureVideoDataOutputSampleBufferDelegate {
    public func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let handler = lock.withLock { _onVideoFrame }
        handler?(pixelBuffer)
    }
}

extension CameraSessionManager: AVCapturePhotoCaptureDelegate {
    public func photoOutput(
        _ output: AVCapturePhotoOutput,
        didFinishProcessingPhoto photo: AVCapturePhoto,
        error: Error?
    ) {
        let captureID = photo.resolvedSettings.uniqueID
        let continuation = lock.withLock { photoContinuations.removeValue(forKey: captureID) }
        guard let continuation else { return }

        if let error {
            continuation.resume(throwing: error)
            return
        }

        guard let pixelBuffer = photo.pixelBuffer else {
            continuation.resume(throwing: CameraSessionError.invalidPhotoBuffer)
            return
        }

        var ciImage = CIImage(cvPixelBuffer: pixelBuffer)
        if let exifOrientation = photo.metadata[kCGImagePropertyOrientation as String] as? Int32 {
            ciImage = ciImage.oriented(forExifOrientation: exifOrientation)
        }

        guard let cgImage = ciContext.createCGImage(ciImage, from: ciImage.extent) else {
            continuation.resume(throwing: CameraSessionError.invalidPhotoBuffer)
            return
        }

        continuation.resume(returning: cgImage)
    }

    public func photoOutput(
        _ output: AVCapturePhotoOutput,
        didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings,
        error: Error?
    ) {
        let captureID = resolvedSettings.uniqueID
        let remaining = lock.withLock { photoContinuations.removeValue(forKey: captureID) }
        guard let remaining else { return }

        remaining.resume(throwing: error ?? CameraSessionError.invalidPhotoBuffer)
    }
}
