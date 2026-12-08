import SwiftUI

// Root container providing the dark chassis backdrop and floating Liquid Glass controls.
struct RootShellView: View {
    var body: some View {
        ZStack {
            Color(red: 0.08, green: 0.08, blue: 0.09)
                .ignoresSafeArea()

            VStack(spacing: 24) {
                Spacer()

                Text("HALATION")
                    .font(.system(.title2, design: .monospaced, weight: .semibold))
                    .tracking(4)
                    .foregroundStyle(.white.opacity(0.9))

                Spacer()

                GlassEffectContainer {
                    HStack(spacing: 16) {
                        Image(systemName: "camera.aperture")
                            .font(.title3)
                            .padding(14)
                            .glassEffect()

                        Image(systemName: "dial.medium")
                            .font(.title3)
                            .padding(14)
                            .glassEffect()
                    }
                }
                .padding(.bottom, 24)
            }
        }
    }
}
