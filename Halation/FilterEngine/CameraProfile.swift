import Foundation
import simd

public enum CameraProfileID: String, CaseIterable, Codable, Sendable, Identifiable {
    case t2Titanium = "t2_titanium"
    case gr28 = "gr28"
    case quick400 = "quick_400"
    case h500 = "h500"
    case sx70 = "sx70"

    public var id: String { rawValue }
}

public enum CameraFrameStyle: String, CaseIterable, Codable, Sendable {
    case none
    case polaroidClassic
}

public struct CameraChassisTheme: Equatable, Sendable {
    public let topPlateRed: Double
    public let topPlateGreen: Double
    public let topPlateBlue: Double
    public let accentRed: Double
    public let accentGreen: Double
    public let accentBlue: Double

    public init(
        topPlateRed: Double,
        topPlateGreen: Double,
        topPlateBlue: Double,
        accentRed: Double,
        accentGreen: Double,
        accentBlue: Double
    ) {
        self.topPlateRed = topPlateRed
        self.topPlateGreen = topPlateGreen
        self.topPlateBlue = topPlateBlue
        self.accentRed = accentRed
        self.accentGreen = accentGreen
        self.accentBlue = accentBlue
    }
}

public struct CameraProfile: Equatable, Sendable, Identifiable {
    public let id: CameraProfileID
    public let displayName: String
    public let formatBadge: String
    public let lensBadge: String
    public let filmStockID: FilmStockID
    public let defaultAspectRatio: AspectRatioPreset
    public let halationTint: SIMD4<Float>
    public let frameStyle: CameraFrameStyle
    public let defaultOptical: OpticalParameters
    public let theme: CameraChassisTheme

    public init(
        id: CameraProfileID,
        displayName: String,
        formatBadge: String,
        lensBadge: String,
        filmStockID: FilmStockID,
        defaultAspectRatio: AspectRatioPreset,
        halationTint: SIMD4<Float>,
        frameStyle: CameraFrameStyle,
        defaultOptical: OpticalParameters,
        theme: CameraChassisTheme
    ) {
        self.id = id
        self.displayName = displayName
        self.formatBadge = formatBadge
        self.lensBadge = lensBadge
        self.filmStockID = filmStockID
        self.defaultAspectRatio = defaultAspectRatio
        self.halationTint = halationTint
        self.frameStyle = frameStyle
        self.defaultOptical = defaultOptical
        self.theme = theme
    }

    public static let allProfiles: [CameraProfile] = [
        // 1. Contax T2 inspired — Champagne titanium 35mm compact
        CameraProfile(
            id: .t2Titanium,
            displayName: "T2 Titanium",
            formatBadge: "135",
            lensBadge: "38mm f/2.8",
            filmStockID: .cine800T,
            defaultAspectRatio: .ratio3x2,
            halationTint: SIMD4<Float>(1.0, 0.26, 0.06, 1.0),
            frameStyle: .none,
            defaultOptical: OpticalParameters(
                halationIntensity: 0.78,
                halationThreshold: 0.74,
                halationRadius: 0.022,
                grainAmount: 0.24,
                grainSize: 1.10,
                vignetteAmount: 0.28,
                chromaticAberration: 0.16,
                leakMode: .off,
                leakSeed: 0.0,
                lutStrength: 0.90
            ),
            theme: CameraChassisTheme(
                topPlateRed: 0.22, topPlateGreen: 0.20, topPlateBlue: 0.18,
                accentRed: 1.0, accentGreen: 0.44, accentBlue: 0.16
            )
        ),
        // 2. Ricoh GR1v inspired — Matte magnesium 28mm street camera
        CameraProfile(
            id: .gr28,
            displayName: "GR28",
            formatBadge: "135",
            lensBadge: "28mm f/2.8",
            filmStockID: .mono400,
            defaultAspectRatio: .ratio3x2,
            halationTint: SIMD4<Float>(0.92, 0.88, 0.82, 1.0),
            frameStyle: .none,
            defaultOptical: OpticalParameters(
                halationIntensity: 0.24,
                halationThreshold: 0.82,
                halationRadius: 0.014,
                grainAmount: 0.44,
                grainSize: 1.35,
                vignetteAmount: 0.36,
                chromaticAberration: 0.04,
                leakMode: .off,
                leakSeed: 0.0,
                lutStrength: 1.0
            ),
            theme: CameraChassisTheme(
                topPlateRed: 0.11, topPlateGreen: 0.115, topPlateBlue: 0.125,
                accentRed: 0.32, accentGreen: 0.86, accentBlue: 0.52
            )
        ),
        // 3. Fujifilm QuickSnap 400 inspired — Disposable 35mm camera
        CameraProfile(
            id: .quick400,
            displayName: "Quick 400",
            formatBadge: "135",
            lensBadge: "32mm f/10",
            filmStockID: .emerald200,
            defaultAspectRatio: .ratio3x2,
            halationTint: SIMD4<Float>(1.0, 0.34, 0.10, 1.0),
            frameStyle: .none,
            defaultOptical: OpticalParameters(
                halationIntensity: 0.45,
                halationThreshold: 0.78,
                halationRadius: 0.018,
                grainAmount: 0.38,
                grainSize: 1.45,
                vignetteAmount: 0.42,
                chromaticAberration: 0.38,
                leakMode: .subtle,
                leakSeed: 0.25,
                lutStrength: 0.92
            ),
            theme: CameraChassisTheme(
                topPlateRed: 0.10, topPlateGreen: 0.21, topPlateBlue: 0.16,
                accentRed: 1.0, accentGreen: 0.56, accentBlue: 0.18
            )
        ),
        // 4. Hasselblad 500C/M inspired — 6x6 medium format SLR
        CameraProfile(
            id: .h500,
            displayName: "H500",
            formatBadge: "120",
            lensBadge: "80mm f/2.8",
            filmStockID: .daylight400,
            defaultAspectRatio: .ratio1x1,
            halationTint: SIMD4<Float>(1.0, 0.32, 0.10, 1.0),
            frameStyle: .none,
            defaultOptical: OpticalParameters(
                halationIntensity: 0.35,
                halationThreshold: 0.82,
                halationRadius: 0.015,
                grainAmount: 0.18,
                grainSize: 0.95,
                vignetteAmount: 0.22,
                chromaticAberration: 0.10,
                leakMode: .off,
                leakSeed: 0.0,
                lutStrength: 0.88
            ),
            theme: CameraChassisTheme(
                topPlateRed: 0.24, topPlateGreen: 0.25, topPlateBlue: 0.27,
                accentRed: 0.96, accentGreen: 0.68, accentBlue: 0.24
            )
        ),
        // 5. Polaroid SX-70 inspired — Folding SLR instant camera
        CameraProfile(
            id: .sx70,
            displayName: "SX-70",
            formatBadge: "INST",
            lensBadge: "116mm f/8",
            filmStockID: .daylight400,
            defaultAspectRatio: .ratio1x1,
            halationTint: SIMD4<Float>(1.0, 0.42, 0.18, 1.0),
            frameStyle: .polaroidClassic,
            defaultOptical: OpticalParameters(
                halationIntensity: 0.62,
                halationThreshold: 0.70,
                halationRadius: 0.028,
                grainAmount: 0.20,
                grainSize: 1.20,
                vignetteAmount: 0.30,
                chromaticAberration: 0.28,
                leakMode: .off,
                leakSeed: 0.0,
                lutStrength: 0.85
            ),
            theme: CameraChassisTheme(
                topPlateRed: 0.26, topPlateGreen: 0.21, topPlateBlue: 0.16,
                accentRed: 1.0, accentGreen: 0.42, accentBlue: 0.16
            )
        )
    ]

    public static func profile(for id: CameraProfileID) -> CameraProfile {
        allProfiles.first(where: { $0.id == id }) ?? allProfiles[0]
    }
}
