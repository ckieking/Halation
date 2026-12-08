import SwiftUI

/// Concentric brushed-metal mechanical shutter release with press travel and haptic feedback.
public struct MechanicalShutterButton: View {
    private let action: () -> Void

    public init(action: @escaping () -> Void) {
        self.action = action
    }

    public var body: some View {
        Button {
            HapticsEngine.shared.playShutterClick()
            action()
        } label: {
            Color.clear
                .frame(width: 76, height: 76)
        }
        .buttonStyle(ShutterButtonStyle())
        .accessibilityLabel("Shutter")
    }
}

private struct ShutterButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        ZStack {
            Circle()
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.40, green: 0.41, blue: 0.44),
                            Color(red: 0.16, green: 0.17, blue: 0.19)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: 76, height: 76)
                .overlay {
                    Circle()
                        .stroke(.white.opacity(0.22), lineWidth: 1.5)
                }
                .shadow(color: .black.opacity(0.75), radius: 6, y: 3)

            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            Color(red: 0.78, green: 0.79, blue: 0.82),
                            Color(red: 0.46, green: 0.47, blue: 0.50)
                        ],
                        center: .topLeading,
                        startRadius: 6,
                        endRadius: 46
                    )
                )
                .frame(width: 58, height: 58)
                .overlay {
                    Circle()
                        .stroke(Color.black.opacity(0.45), lineWidth: 1)
                }
                .scaleEffect(configuration.isPressed && !reduceMotion ? 0.93 : 1.0)
                .animation(
                    reduceMotion ? nil : .easeOut(duration: 0.08),
                    value: configuration.isPressed
                )
        }
        .frame(minWidth: 76, minHeight: 76)
        .contentShape(Circle())
    }
}
