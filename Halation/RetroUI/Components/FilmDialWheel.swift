import SwiftUI

/// Tactile EV exposure compensation wheel with Liquid Glass floating capsule.
public struct ExposureDialControl: View {
    @Binding public var exposureEV: Double
    nonisolated private static let steps: [Double] = [-2.0, -1.5, -1.0, -0.5, 0.0, 0.5, 1.0, 1.5, 2.0]

    public init(exposureEV: Binding<Double>) {
        self._exposureEV = exposureEV
    }

    public var body: some View {
        HStack(spacing: 4) {
            Button {
                step(by: -1)
            } label: {
                Image(systemName: "minus")
                    .font(.caption.weight(.bold))
                    .frame(width: 44, height: 36)
            }
            .buttonStyle(.plain)

            Text(Self.formattedEV(exposureEV))
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .foregroundStyle(
                    abs(exposureEV) > 0.01
                        ? Color(red: 1.0, green: 0.48, blue: 0.18)
                        : .white.opacity(0.9)
                )
                .frame(minWidth: 56)

            Button {
                step(by: 1)
            } label: {
                Image(systemName: "plus")
                    .font(.caption.weight(.bold))
                    .frame(width: 44, height: 36)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 6)
        .frame(minHeight: 44)
        .glassEffect(.regular.interactive(), in: .capsule)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Exposure Compensation")
        .accessibilityValue(Self.formattedEV(exposureEV))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment:
                step(by: 1)
            case .decrement:
                step(by: -1)
            @unknown default:
                break
            }
        }
    }

    nonisolated public static func formattedEV(_ value: Double) -> String {
        if abs(value) < 0.05 { return "0.0 EV" }
        return String(format: "%+.1f EV", value)
    }

    nonisolated public static func steppedValue(from current: Double, delta: Int) -> Double {
        let currentIndex = steps.enumerated().min(by: {
            abs($0.element - current) < abs($1.element - current)
        })?.offset ?? 4
        let nextIndex = min(max(currentIndex + delta, 0), steps.count - 1)
        return steps[nextIndex]
    }

    private func step(by delta: Int) {
        let next = Self.steppedValue(from: exposureEV, delta: delta)
        guard next != exposureEV else { return }
        exposureEV = next
        HapticsEngine.shared.playDialDetent()
    }
}
