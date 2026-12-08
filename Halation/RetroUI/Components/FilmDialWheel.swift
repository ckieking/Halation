import SwiftUI

/// Tactile EV exposure compensation wheel with Liquid Glass floating capsule.
public struct ExposureDialControl: View {
    @Binding public var exposureEV: Double
    private let steps: [Double] = [-2.0, -1.5, -1.0, -0.5, 0.0, 0.5, 1.0, 1.5, 2.0]

    public init(exposureEV: Binding<Double>) {
        self._exposureEV = exposureEV
    }

    public var body: some View {
        HStack(spacing: 8) {
            Button {
                step(by: -1)
            } label: {
                Image(systemName: "minus")
                    .font(.caption.weight(.bold))
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Decrease Exposure")

            Text(formattedEV)
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .foregroundStyle(
                    abs(exposureEV) > 0.01
                        ? Color(red: 1.0, green: 0.48, blue: 0.18)
                        : .white.opacity(0.9)
                )
                .frame(minWidth: 44)

            Button {
                step(by: 1)
            } label: {
                Image(systemName: "plus")
                    .font(.caption.weight(.bold))
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Increase Exposure")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .glassEffect(.regular, in: .capsule)
        .frame(minHeight: 44)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Exposure Compensation")
        .accessibilityValue(formattedEV)
    }

    private var formattedEV: String {
        if abs(exposureEV) < 0.05 { return "0.0 EV" }
        return String(format: "%+.1f", exposureEV)
    }

    private func step(by delta: Int) {
        let currentIndex = steps.enumerated().min(by: {
            abs($0.element - exposureEV) < abs($1.element - exposureEV)
        })?.offset ?? 4
        let nextIndex = min(max(currentIndex + delta, 0), steps.count - 1)
        guard nextIndex != currentIndex else { return }
        exposureEV = steps[nextIndex]
        HapticsEngine.shared.playDialDetent()
    }
}
