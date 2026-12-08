import SwiftUI

public enum RetroLeakOption: Int, CaseIterable, Sendable, Identifiable {
    case off = 0
    case subtle = 1
    case random = 2

    public var id: Int { rawValue }

    public var title: String {
        switch self {
        case .off: return "OFF"
        case .subtle: return "SUBTLE"
        case .random: return "RANDOM"
        }
    }
}

public struct RetroOpticalConfig: Equatable, Sendable {
    public var halationIntensity: Double
    public var halationRadius: Double
    public var grainAmount: Double
    public var grainSize: Double
    public var vignetteAmount: Double
    public var chromaticAberration: Double
    public var leakOption: RetroLeakOption

    public init(
        halationIntensity: Double = 0.85,
        halationRadius: Double = 0.024,
        grainAmount: Double = 0.30,
        grainSize: Double = 1.25,
        vignetteAmount: Double = 0.35,
        chromaticAberration: Double = 0.25,
        leakOption: RetroLeakOption = .off
    ) {
        self.halationIntensity = halationIntensity
        self.halationRadius = halationRadius
        self.grainAmount = grainAmount
        self.grainSize = grainSize
        self.vignetteAmount = vignetteAmount
        self.chromaticAberration = chromaticAberration
        self.leakOption = leakOption
    }
}

/// Expandable optical tuning drawer styled with native Liquid Glass.
public struct OpticalDrawerView: View {
    @Binding public var config: RetroOpticalConfig
    public let onReset: () -> Void
    public let onClose: () -> Void

    public init(
        config: Binding<RetroOpticalConfig>,
        onReset: @escaping () -> Void,
        onClose: @escaping () -> Void
    ) {
        self._config = config
        self.onReset = onReset
        self.onClose = onClose
    }

    public var body: some View {
        VStack(spacing: 14) {
            HStack {
                Text("OPTICAL LAB")
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .tracking(2)
                    .foregroundStyle(Color(red: 1.0, green: 0.48, blue: 0.18))

                Spacer()

                // Avoid nesting .glass buttons inside an already-glass drawer container.
                HStack(spacing: 8) {
                    Button("RESET") {
                        HapticsEngine.shared.playDialDetent()
                        onReset()
                    }
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .buttonStyle(.bordered)
                    .tint(.white.opacity(0.85))
                    .frame(minHeight: 36)

                    Button {
                        onClose()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.caption.weight(.bold))
                            .frame(minWidth: 32, minHeight: 28)
                    }
                    .buttonStyle(.bordered)
                    .tint(.white.opacity(0.85))
                    .accessibilityLabel("Close Optical Drawer")
                }
            }

            VStack(spacing: 10) {
                OpticalSliderRow(label: "HALATION", value: $config.halationIntensity, range: 0...1.5, format: "%.2f")
                OpticalSliderRow(label: "RADIUS", value: $config.halationRadius, range: 0.005...0.06, format: "%.3f")
                OpticalSliderRow(label: "GRAIN", value: $config.grainAmount, range: 0...1.0, format: "%.2f")
                OpticalSliderRow(label: "GRAIN SIZE", value: $config.grainSize, range: 0.5...2.5, format: "%.2f")
                OpticalSliderRow(label: "VIGNETTE", value: $config.vignetteAmount, range: 0...1.0, format: "%.2f")
                OpticalSliderRow(label: "FRINGE", value: $config.chromaticAberration, range: 0...1.0, format: "%.2f")

                HStack {
                    Text("LEAK")
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.78))
                        .frame(width: 82, alignment: .leading)

                    Picker("Light Leak", selection: $config.leakOption) {
                        ForEach(RetroLeakOption.allCases) { option in
                            Text(option.title).tag(option)
                        }
                    }
                    .pickerStyle(.segmented)
                }
            }
        }
        .padding(18)
        .glassEffect(.regular, in: .rect(cornerRadius: 24))
        .padding(.horizontal, 16)
    }
}

private struct OpticalSliderRow: View {
    let label: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let format: String

    var body: some View {
        HStack(spacing: 10) {
            Text(label)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(.white.opacity(0.78))
                .frame(width: 82, alignment: .leading)

            Slider(value: $value, in: range)
                .tint(Color(red: 1.0, green: 0.42, blue: 0.14))
                .accessibilityLabel(label)
                .accessibilityValue(String(format: format, value))

            Text(String(format: format, value))
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(.white.opacity(0.92))
                .frame(width: 44, alignment: .trailing)
        }
    }
}
