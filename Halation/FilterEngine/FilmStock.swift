import Foundation

public enum FilmStockID: String, CaseIterable, Codable, Sendable, Identifiable {
    case cine800T = "cine_800t"
    case daylight400 = "daylight_400"
    case emerald200 = "emerald_200"
    case mono400 = "mono_400"

    public var id: String { rawValue }
}

public enum AspectRatioPreset: String, CaseIterable, Codable, Sendable, Identifiable {
    case ratio3x2 = "3:2"
    case ratio4x3 = "4:3"
    case ratio1x1 = "1:1"
    case ratio16x9 = "16:9"

    public var id: String { rawValue }

    /// Numeric width-to-height ratio in portrait orientation (height >= width when <= 1).
    public var portraitRatio: Double {
        switch self {
        case .ratio3x2: return 2.0 / 3.0
        case .ratio4x3: return 3.0 / 4.0
        case .ratio1x1: return 1.0
        case .ratio16x9: return 9.0 / 16.0
        }
    }
}

public enum LeakMode: String, CaseIterable, Codable, Sendable, Identifiable {
    case off
    case subtle
    case random

    public var id: String { rawValue }
}

public struct FilmStock: Equatable, Sendable, Identifiable {
    public let id: FilmStockID
    public let displayName: String
    public let nominalISO: Int
    public let lutResourceName: String
    public let defaultOptical: OpticalParameters

    public init(
        id: FilmStockID,
        displayName: String,
        nominalISO: Int,
        lutResourceName: String,
        defaultOptical: OpticalParameters
    ) {
        self.id = id
        self.displayName = displayName
        self.nominalISO = nominalISO
        self.lutResourceName = lutResourceName
        self.defaultOptical = defaultOptical
    }

    public static let allStocks: [FilmStock] = [
        FilmStock(
            id: .cine800T,
            displayName: "Cine 800T",
            nominalISO: 800,
            lutResourceName: "cine_800t",
            defaultOptical: OpticalParameters(
                halationIntensity: 0.85,
                halationThreshold: 0.72,
                halationRadius: 0.024,
                grainAmount: 0.30,
                grainSize: 1.25,
                vignetteAmount: 0.35,
                chromaticAberration: 0.25,
                leakMode: .off,
                leakSeed: 0.0,
                lutStrength: 0.90
            )
        ),
        FilmStock(
            id: .daylight400,
            displayName: "Daylight 400",
            nominalISO: 400,
            lutResourceName: "daylight_400",
            defaultOptical: OpticalParameters(
                halationIntensity: 0.42,
                halationThreshold: 0.80,
                halationRadius: 0.016,
                grainAmount: 0.24,
                grainSize: 1.05,
                vignetteAmount: 0.22,
                chromaticAberration: 0.14,
                leakMode: .off,
                leakSeed: 0.0,
                lutStrength: 0.88
            )
        ),
        FilmStock(
            id: .emerald200,
            displayName: "Emerald 200",
            nominalISO: 200,
            lutResourceName: "emerald_200",
            defaultOptical: OpticalParameters(
                halationIntensity: 0.28,
                halationThreshold: 0.84,
                halationRadius: 0.014,
                grainAmount: 0.16,
                grainSize: 0.90,
                vignetteAmount: 0.18,
                chromaticAberration: 0.12,
                leakMode: .off,
                leakSeed: 0.0,
                lutStrength: 0.92
            )
        ),
        FilmStock(
            id: .mono400,
            displayName: "Mono 400",
            nominalISO: 400,
            lutResourceName: "mono_400",
            defaultOptical: OpticalParameters(
                halationIntensity: 0.22,
                halationThreshold: 0.82,
                halationRadius: 0.015,
                grainAmount: 0.42,
                grainSize: 1.40,
                vignetteAmount: 0.38,
                chromaticAberration: 0.0,
                leakMode: .off,
                leakSeed: 0.0,
                lutStrength: 1.0
            )
        )
    ]

    public static func stock(for id: FilmStockID) -> FilmStock {
        allStocks.first(where: { $0.id == id }) ?? allStocks[0]
    }
}
