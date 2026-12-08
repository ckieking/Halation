import Foundation
import simd

public struct OpticalParameters: Equatable, Codable, Sendable {
    public var halationIntensity: Float
    public var halationThreshold: Float
    public var halationRadius: Float
    public var grainAmount: Float
    public var grainSize: Float
    public var vignetteAmount: Float
    public var chromaticAberration: Float
    public var leakMode: LeakMode
    public var leakSeed: Float
    public var lutStrength: Float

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
        self.halationIntensity = Self.clamp(halationIntensity, min: 0, max: 1.5)
        self.halationThreshold = Self.clamp(halationThreshold, min: 0.3, max: 0.98)
        self.halationRadius = Self.clamp(halationRadius, min: 0.002, max: 0.06)
        self.grainAmount = Self.clamp(grainAmount, min: 0, max: 1.0)
        self.grainSize = Self.clamp(grainSize, min: 0.5, max: 2.5)
        self.vignetteAmount = Self.clamp(vignetteAmount, min: 0, max: 1.0)
        self.chromaticAberration = Self.clamp(chromaticAberration, min: 0, max: 1.0)
        self.leakMode = leakMode
        self.leakSeed = leakSeed
        self.lutStrength = Self.clamp(lutStrength, min: 0, max: 1.0)
    }

    private static func clamp(_ value: Float, min lower: Float, max upper: Float) -> Float {
        Swift.min(Swift.max(value, lower), upper)
    }
}

/// Immutable parameter snapshot passed to the Metal render pipeline per frame or capture.
public struct RenderParameters: Equatable, Sendable {
    public let filmStock: FilmStock
    public let exposureEV: Float
    public let aspectRatio: AspectRatioPreset
    public let dateStampEnabled: Bool
    public let optical: OpticalParameters
    public let frameSeed: Float

    public init(
        filmStock: FilmStock,
        exposureEV: Float = 0.0,
        aspectRatio: AspectRatioPreset = .ratio3x2,
        dateStampEnabled: Bool = true,
        opticalOverride: OpticalParameters? = nil,
        frameSeed: Float = 0.0
    ) {
        self.filmStock = filmStock
        self.exposureEV = Swift.min(Swift.max(exposureEV, -2.0), 2.0)
        self.aspectRatio = aspectRatio
        self.dateStampEnabled = dateStampEnabled
        self.optical = opticalOverride ?? filmStock.defaultOptical
        self.frameSeed = frameSeed
    }

    public func resettingOpticalToStockDefault() -> RenderParameters {
        RenderParameters(
            filmStock: filmStock,
            exposureEV: exposureEV,
            aspectRatio: aspectRatio,
            dateStampEnabled: dateStampEnabled,
            opticalOverride: nil,
            frameSeed: frameSeed
        )
    }
}

/// Metal uniform buffer layout matching `HalationUniforms` in HalationShaders.metal.
public struct HalationUniforms: Sendable {
    public var halationTint: SIMD4<Float>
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

    public init(parameters: RenderParameters, imageWidth: Int, imageHeight: Int) {
        let shortEdge = Float(max(1, min(imageWidth, imageHeight)))
        let radiusPixels = parameters.optical.halationRadius * shortEdge

        // Deep red-orange halation tint modeling anti-halation backing reflection.
        self.halationTint = SIMD4<Float>(1.0, 0.26, 0.06, 1.0)
        self.exposureEV = parameters.exposureEV
        self.halationIntensity = parameters.optical.halationIntensity
        self.halationThreshold = parameters.optical.halationThreshold
        self.blurStepPixels = max(1.0, radiusPixels / 4.0)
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
        self.frameSeed = parameters.frameSeed
    }
}
