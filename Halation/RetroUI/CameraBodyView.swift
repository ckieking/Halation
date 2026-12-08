import SwiftUI

public struct RetroFilmPresetItem: Equatable, Identifiable, Sendable {
    public let id: String
    public let name: String
    public let isoLabel: String

    public init(id: String, name: String, isoLabel: String) {
        self.id = id
        self.name = name
        self.isoLabel = isoLabel
    }

    public static let defaults: [RetroFilmPresetItem] = [
        RetroFilmPresetItem(id: "cine_800t", name: "Cine 800T", isoLabel: "800"),
        RetroFilmPresetItem(id: "daylight_400", name: "Daylight 400", isoLabel: "400"),
        RetroFilmPresetItem(id: "emerald_200", name: "Emerald 200", isoLabel: "200"),
        RetroFilmPresetItem(id: "mono_400", name: "Mono 400", isoLabel: "400")
    ]
}

/// Tactile retro film camera chassis combining procedural metal/leather surfaces with native Liquid Glass controls.
public struct CameraBodyView<ViewfinderContent: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var selectedFilmIndex = 0
    @State private var flashIndex = 0
    @State private var ratioIndex = 0
    @State private var dateStampEnabled = true
    @State private var showGrid = false
    @State private var showOpticalDrawer = false
    @State private var exposureEV = 0.0
    @State private var exposureCount = 0
    @State private var shutterBlackout = false
    @State private var focusPoint: CGPoint?
    @State private var opticalConfig = RetroOpticalConfig()

    private let filmPresets: [RetroFilmPresetItem]
    private let ratios = ["3:2", "4:3", "1:1", "16:9"]
    private let flashIcons = ["bolt.badge.a.fill", "bolt.fill", "bolt.slash.fill"]
    private let onCapture: () -> Void
    private let onOpenGallery: () -> Void
    private let viewfinderContent: () -> ViewfinderContent

    public init(
        filmPresets: [RetroFilmPresetItem] = RetroFilmPresetItem.defaults,
        onCapture: @escaping () -> Void = {},
        onOpenGallery: @escaping () -> Void = {},
        @ViewBuilder viewfinderContent: @escaping () -> ViewfinderContent
    ) {
        self.filmPresets = filmPresets
        self.onCapture = onCapture
        self.onOpenGallery = onOpenGallery
        self.viewfinderContent = viewfinderContent
    }

    public var body: some View {
        ZStack {
            PebbledLeatherSurface()
                .ignoresSafeArea()

            VStack(spacing: 0) {
                topMetalDeck

                viewfinderFrame
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)

                Spacer(minLength: 6)

                bottomControlDeck
            }

            if showOpticalDrawer {
                VStack {
                    Spacer()
                    OpticalDrawerView(
                        config: $opticalConfig,
                        onReset: { opticalConfig = RetroOpticalConfig() },
                        onClose: { showOpticalDrawer = false }
                    )
                    .padding(.bottom, 132)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
    }

    private var topMetalDeck: some View {
        BrushedMetalSurface()
            .frame(height: 62)
            .overlay {
                HStack(spacing: 12) {
                    GlassEffectContainer {
                        HStack(spacing: 8) {
                            Button {
                                flashIndex = (flashIndex + 1) % flashIcons.count
                                HapticsEngine.shared.playDialDetent()
                            } label: {
                                HStack(spacing: 6) {
                                    RetroAmberLED(isActive: flashIndex != 2, size: 7)
                                    Image(systemName: flashIcons[flashIndex])
                                        .font(.subheadline.weight(.semibold))
                                }
                                .frame(minWidth: 44, minHeight: 36)
                            }
                            .buttonStyle(.glass)
                            .accessibilityLabel("Flash Mode")

                            Button {
                                ratioIndex = (ratioIndex + 1) % ratios.count
                                HapticsEngine.shared.playDialDetent()
                            } label: {
                                Text(ratios[ratioIndex])
                                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                                    .frame(minWidth: 44, minHeight: 36)
                            }
                            .buttonStyle(.glass)
                            .accessibilityLabel("Aspect Ratio")
                            .accessibilityValue(ratios[ratioIndex])

                            Button {
                                dateStampEnabled.toggle()
                                HapticsEngine.shared.playDialDetent()
                            } label: {
                                Image(systemName: "calendar")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(
                                        dateStampEnabled
                                            ? Color(red: 1.0, green: 0.45, blue: 0.16)
                                            : .white.opacity(0.65)
                                    )
                                    .frame(minWidth: 38, minHeight: 36)
                            }
                            .buttonStyle(.glass)
                            .accessibilityLabel("Date Stamp")
                            .accessibilityValue(dateStampEnabled ? "On" : "Off")

                            Button {
                                showGrid.toggle()
                                HapticsEngine.shared.playDialDetent()
                            } label: {
                                Image(systemName: "grid")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(showGrid ? .white : .white.opacity(0.65))
                                    .frame(minWidth: 38, minHeight: 36)
                            }
                            .buttonStyle(.glass)
                            .accessibilityLabel("Composition Grid")
                        }
                    }

                    Spacer()

                    FrameCounterView(count: exposureCount)
                }
                .padding(.horizontal, 14)
            }
    }

    private var viewfinderFrame: some View {
        GeometryReader { geo in
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.black)

                viewfinderContent()
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay {
                        if showGrid {
                            RuleOfThirdsGrid()
                                .stroke(.white.opacity(0.28), lineWidth: 0.75)
                        }
                    }
                    .overlay {
                        if shutterBlackout {
                            Color.black.opacity(0.85)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                    }
                    .overlay {
                        if let point = focusPoint {
                            Circle()
                                .stroke(Color(red: 1.0, green: 0.48, blue: 0.16), lineWidth: 1.5)
                                .frame(width: 54, height: 54)
                                .position(point)
                        }
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { location in
                        focusPoint = location
                        HapticsEngine.shared.playDialDetent()
                        Task { @MainActor in
                            try? await Task.sleep(for: .seconds(0.9))
                            if focusPoint == location {
                                focusPoint = nil
                            }
                        }
                    }
            }
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(
                        LinearGradient(
                            colors: [.white.opacity(0.22), .black.opacity(0.85)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 2
                    )
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }

    private var bottomControlDeck: some View {
        VStack(spacing: 12) {
            HStack {
                ExposureDialControl(exposureEV: $exposureEV)

                Spacer()

                Button {
                    withAnimation(reduceMotion ? nil : .spring(duration: 0.32)) {
                        showOpticalDrawer.toggle()
                    }
                    HapticsEngine.shared.playDialDetent()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "slider.horizontal.3")
                        Text(filmPresets[selectedFilmIndex].name.uppercased())
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .frame(minHeight: 44)
                }
                .buttonStyle(.glass)
                .accessibilityLabel("Optical Tuning and Film Stock")
                .accessibilityValue(filmPresets[selectedFilmIndex].name)
            }
            .padding(.horizontal, 16)

            HStack(alignment: .center) {
                Button(action: onOpenGallery) {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.white.opacity(0.08))
                        .frame(width: 50, height: 50)
                        .overlay {
                            Image(systemName: "photo.stack")
                                .font(.title3)
                                .foregroundStyle(.white.opacity(0.85))
                        }
                }
                .buttonStyle(.plain)
                .glassEffect(.regular, in: .rect(cornerRadius: 12))
                .frame(minWidth: 50, minHeight: 50)
                .accessibilityLabel("Halation Gallery")

                Spacer()

                MechanicalShutterButton {
                    triggerCaptureVisual()
                    onCapture()
                }

                Spacer()

                Button {
                    selectedFilmIndex = (selectedFilmIndex + 1) % filmPresets.count
                    HapticsEngine.shared.playDialDetent()
                } label: {
                    VStack(spacing: 2) {
                        Text("ISO")
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.6))
                        Text(filmPresets[selectedFilmIndex].isoLabel)
                            .font(.system(size: 13, weight: .bold, design: .monospaced))
                            .foregroundStyle(Color(red: 1.0, green: 0.48, blue: 0.18))
                    }
                    .frame(width: 50, height: 50)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular, in: .rect(cornerRadius: 12))
                .accessibilityLabel("Switch Film Stock")
                .accessibilityValue(filmPresets[selectedFilmIndex].name)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 16)
        }
        .padding(.top, 10)
        .background(
            BrushedMetalSurface()
                .opacity(0.95)
                .ignoresSafeArea(edges: .bottom)
        )
    }

    private func triggerCaptureVisual() {
        exposureCount += 1
        guard !reduceMotion else { return }
        shutterBlackout = true
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(90))
            shutterBlackout = false
        }
    }
}

private struct RuleOfThirdsGrid: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        for idx in 1...2 {
            let x = rect.minX + rect.width * CGFloat(idx) / 3.0
            path.move(to: CGPoint(x: x, y: rect.minY))
            path.addLine(to: CGPoint(x: x, y: rect.maxY))

            let y = rect.minY + rect.height * CGFloat(idx) / 3.0
            path.move(to: CGPoint(x: rect.minX, y: y))
            path.addLine(to: CGPoint(x: rect.maxX, y: y))
        }
        return path
    }
}
