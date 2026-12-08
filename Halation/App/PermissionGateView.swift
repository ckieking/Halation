import SwiftUI
import UIKit

/// Retro-styled permission onboarding and blocked-state fallback view.
public struct PermissionGateView: View {
    @Environment(\.openURL) private var openURL

    public let readiness: AppPermissionReadiness
    public let onRequestAccess: () -> Void

    public init(
        readiness: AppPermissionReadiness,
        onRequestAccess: @escaping () -> Void
    ) {
        self.readiness = readiness
        self.onRequestAccess = onRequestAccess
    }

    public var body: some View {
        ZStack {
            PebbledLeatherSurface()
                .ignoresSafeArea()

            VStack(spacing: 24) {
                Spacer()

                VStack(spacing: 10) {
                    RetroAmberLED(isActive: true, size: 12)
                    Text("HALATION")
                        .font(.system(size: 28, weight: .bold, design: .monospaced))
                        .tracking(6)
                        .foregroundStyle(.white)
                    Text(AppVersion.displayString)
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                        .foregroundStyle(Color(red: 1.0, green: 0.48, blue: 0.18))
                }

                VStack(spacing: 12) {
                    Text(headline)
                        .font(.headline)
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)

                    Text(description)
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.75))
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 32)

                if readiness == .needsOnboarding {
                    Button(action: onRequestAccess) {
                        Text("Allow Camera & Photos")
                            .font(.system(.body, design: .monospaced, weight: .semibold))
                            .padding(.horizontal, 24)
                            .padding(.vertical, 12)
                    }
                    .buttonStyle(.glassProminent)
                    .tint(Color(red: 1.0, green: 0.40, blue: 0.14))
                } else if readiness == .cameraBlocked || readiness == .photosBlocked {
                    Button {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            openURL(url)
                        }
                    } label: {
                        Text("Open Settings")
                            .font(.system(.body, design: .monospaced, weight: .semibold))
                            .padding(.horizontal, 24)
                            .padding(.vertical, 12)
                    }
                    .buttonStyle(.glassProminent)
                    .tint(Color(red: 1.0, green: 0.40, blue: 0.14))
                }

                Spacer()
            }
        }
    }

    private var headline: String {
        switch readiness {
        case .needsOnboarding:
            return "Ready to Shoot Film"
        case .cameraBlocked:
            return "Camera Access Required"
        case .photosBlocked:
            return "Photo Library Access Required"
        case .readyFull, .readyLimited:
            return "Permissions Granted"
        }
    }

    private var description: String {
        switch readiness {
        case .needsOnboarding:
            return "Halation uses your camera for live film preview and saves captured photos directly to your photo library."
        case .cameraBlocked:
            return "Enable camera access in Settings to preview and capture photos."
        case .photosBlocked:
            return "Enable photo library access in Settings to save and view your Halation photos."
        case .readyFull, .readyLimited:
            return "Camera and photo library permissions are active."
        }
    }
}
