import Foundation
import simd

public struct OpticalParameters: Equatable, Codable, Sendable {
    public var halationIntensity: Float {
        didSet { halationIntensity = Self.clamp(halationIntensity, min: 0, max: 1.5, fallback: 0.5) }
    }
    public var halationThreshold: Float {
        didSet { halationThreshold = Self.clamp(halationThreshold, min: 0.3, max: 0.98, fallback: 0.78) }
    }
    public var halationRadius: Float {
        didSet { halationRadius = Self.clamp(halationRadius, min: 0.002, max: 0.06, fallback: 0.018) }
    }
    public var grainAmount: Float {
        didSet { grainAmount = Self.clamp(grainAmount, min: 0, max: 1.0, fallback: 0.25) }
    }
    public var grainSize: Float {
        didSet { grainSize = Self.clamp(grainSize, min: 0.5, max: 2.5, fallback: 1.1) }
    }
    public var vignetteAmount: Float {
        didSet { vignetteAmount = Self.clamp(vignetteAmount, min: 0, max: 1.0, fallback: 0.25) }
    }
    public var chromaticAberration: Float {
        didSet { chromaticAberration = Self.clamp(chromaticAberration, min: 0, max: 1.0, fallback: 0.15) }
    }
    public var leakMode: LeakMode
    public var leakSeed: Float
    public var lutStrength: Float {
        didSet { lutStrength = Self.clamp(lutStrength, min: 0, max: 1.0, fallback: 0.9) }
    }

    public init(
        halationIntensity: Float = 0.5,
        halationThreshold: Float = 0.78,
        halationRadius: Float = 0.018,
        grainAmount: Float = 0.25,
        grainSize: Float = 1.1,
        vignetteAmount: Float = 0.25,
        chromaticAberration: Float = 0.15,
        leakMode: LeakMode = .off,
        leakSeed: Float = 0.0,
        lutStrength: Float = 0.9
    ) {
        self.halationIntensity = Self.clamp(halationIntensity, min: 0, max: 1.5, fallback: 0.5)
        self.halationThreshold = Self.clamp(halationThreshold, min: 0.3, max: 0.98, fallback: 0.78)
        self.halationRadius = Self.clamp(halationRadius, min: 0.002, max: 0.06, fallback: 0.018)
        self.grainAmount = Self.clamp(grainAmount, min: 0, max: 1.0, fallback: 0.25)
        self.grainSize = Self.clamp(grainSize, min: 0.5, max: 2.5, fallback: 1.1)
        self.vignetteAmount = Self.clamp(vignetteAmount, min: 0, max: 1.0, fallback: 0.25)
        self.chromaticAberration = Self.clamp(chromaticAberration, min: 0, max: 1.0, fallback: 0.15)
        self.leakMode = leakMode
        self.leakSeed = leakSeed.isFinite ? leakSeed : 0.0
        self.lutStrength = Self.clamp(lutStrength, min: 0, max: 1.0, fallback: 0.9)
    }

    private static func clamp(_ value: Float, min lower: Float, max upper: Float, fallback: Float) -> Float {
        guard value.isFinite else { return fallback }
        return Swift.min(Swift.max(value, lower), upper)
    }
}

/// Immutable parameter snapshot passed to the Metal render pipeline per frame or capture.
public struct RenderParameters: Equatable, Sendable {
    public let filmStock: FilmStock
    public let exposureEV: Float
    public let aspectRatio: AspectRatioPreset
    public let dateStampEnabled: Bool
    public let optical: OpticalParameters
    public let halationTint: SIMD4<Float>
    public let frameStyle: CameraFrameStyle
    public let frameSeed: Float

    public init(
        filmStock: FilmStock,
        exposureEV: Float = 0.0,
        aspectRatio: AspectRatioPreset = .ratio3x2,
        dateStampEnabled: Bool = true,
        opticalOverride: OpticalParameters? = nil,
        halationTint: SIMD4<Float> = SIMD4<Float>(1.0, 0.26, 0.06, 1.0),
        frameStyle: CameraFrameStyle = .none,
        frameSeed: Float = 0.0
    ) {
        self.filmStock = filmStock
        let safeEV = exposureEV.isFinite ? exposureEV : 0.0
        self.exposureEV = Swift.min(Swift.max(safeEV, -2.0), 2.0)
        self.aspectRatio = aspectRatio
        self.dateStampEnabled = dateStampEnabled
        self.optical = opticalOverride ?? filmStock.defaultOptical
        self.halationTint = halationTint
        self.frameStyle = frameStyle
        self.frameSeed = frameSeed.isFinite ? frameSeed : 0.0
    }

    public func resettingOpticalToStockDefault() -> RenderParameters {
        RenderParameters(
            filmStock: filmStock,
            exposureEV: exposureEV,
            aspectRatio: aspectRatio,
            dateStampEnabled: dateStampEnabled,
            opticalOverride: nil,
            halationTint: halationTint,
            frameStyle: frameStyle,
            frameSeed: frameSeed
        )
    }
}

/// Metal uniform buffer layout matching `HalationUniforms` in HalationShaders.metal.
public struct HalationUniforms: Sendable {
    public var halationTint: SIMD4<Float>
    public var lutDomainMin: SIMD4<Float>
    public var lutDomainMax: SIMD4<Float>
    public var exposureEV: Float
    public var halationIntensity: Float
    public var halationThreshold: Float
    public var blurStepPixels: Float
    public var grainAmount: Float
    public var grainSize: Float
    public var vignetteAmount: Float
    public var chromaticAberration: Float
    public var leakIntensity: Float
    public var leakSeed: Float
    public var lutStrength: Float
    public var frameSeed: Float

    public init(
        parameters: RenderParameters,
        imageWidth: Int,
        imageHeight: Int,
        lutDomainMin: SIMD3<Float> = SIMD3<Float>(0, 0, 0),
        lutDomainMax: SIMD3<Float> = SIMD3<Float>(1, 1, 1)
    ) {
        let shortEdge = Float(max(1, min(imageWidth, imageHeight)))
        // Blur runs on 1/4-resolution highlight buffer; scale step accordingly to avoid sparse sampling artifacts.
        let radiusPixels = parameters.optical.halationRadius * shortEdge
        let quarterRadius = radiusPixels * 0.25

        self.halationTint = parameters.halationTint
        self.lutDomainMin = SIMD4<Float>(lutDomainMin.x, lutDomainMin.y, lutDomainMin.z, 0.0)
        self.lutDomainMax = SIMD4<Float>(lutDomainMax.x, lutDomainMax.y, lutDomainMax.z, 1.0)
        self.exposureEV = parameters.exposureEV
        self.halationIntensity = parameters.optical.halationIntensity
        self.halationThreshold = parameters.optical.halationThreshold
        self.blurStepPixels = max(1.0, quarterRadius / 4.0)
        self.grainAmount = parameters.optical.grainAmount
        self.grainSize = parameters.optical.grainSize
        self.vignetteAmount = parameters.optical.vignetteAmount
        self.chromaticAberration = parameters.optical.chromaticAberration

        switch parameters.optical.leakMode {
        case .off:
            self.leakIntensity = 0.0
        case .subtle:
            self.leakIntensity = 0.35
        case .random:
            self.leakIntensity = 0.65
        }

        self.leakSeed = parameters.optical.leakSeed
        self.lutStrength = parameters.optical.lutStrength
        // Keep seed fractional in [0, 100) so 32-bit float addition preserves pixel coordinate precision.
        let wrappedSeed = (parameters.frameSeed * 0.137).truncatingRemainder(dividingBy: 1.0)
        self.frameSeed = abs(wrappedSeed) * 100.0
    }
}
