import Observation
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

public enum RetroFlashSetting: Int, CaseIterable, Sendable {
    case auto = 0
    case on = 1
    case off = 2

    public var systemImage: String {
        switch self {
        case .auto: return "bolt.badge.a.fill"
        case .on: return "bolt.fill"
        case .off: return "bolt.slash.fill"
        }
    }

    public var label: String {
        switch self {
        case .auto: return "Auto"
        case .on: return "On"
        case .off: return "Off"
        }
    }

    public var next: RetroFlashSetting {
        let all = Self.allCases
        return all[(rawValue + 1) % all.count]
    }
}

public enum RetroRatioSetting: Int, CaseIterable, Sendable {
    case ratio3x2 = 0
    case ratio4x3 = 1
    case ratio1x1 = 2
    case ratio16x9 = 3

    public var title: String {
        switch self {
        case .ratio3x2: return "3:2"
        case .ratio4x3: return "4:3"
        case .ratio1x1: return "1:1"
        case .ratio16x9: return "16:9"
        }
    }

    public var portraitAspect: CGFloat {
        switch self {
        case .ratio3x2: return 2.0 / 3.0
        case .ratio4x3: return 3.0 / 4.0
        case .ratio1x1: return 1.0
        case .ratio16x9: return 9.0 / 16.0
        }
    }

    public var next: RetroRatioSetting {
        let all = Self.allCases
        return all[(rawValue + 1) % all.count]
    }
}

@MainActor
@Observable
public final class CameraControlState {
    public var selectedFilmID: String
    public var flashSetting: RetroFlashSetting
    public var ratioSetting: RetroRatioSetting
    public var dateStampEnabled: Bool
    public var showGrid: Bool
    public var exposureEV: Double
    public var exposureCount: Int
    public var opticalConfig: RetroOpticalConfig

    public init(
        selectedFilmID: String = RetroFilmPresetItem.defaults[0].id,
        flashSetting: RetroFlashSetting = .auto,
        ratioSetting: RetroRatioSetting = .ratio3x2,
        dateStampEnabled: Bool = true,
        showGrid: Bool = false,
        exposureEV: Double = 0.0,
        exposureCount: Int = 0,
        opticalConfig: RetroOpticalConfig = RetroOpticalConfig()
    ) {
        self.selectedFilmID = selectedFilmID
        self.flashSetting = flashSetting
        self.ratioSetting = ratioSetting
        self.dateStampEnabled = dateStampEnabled
        self.showGrid = showGrid
        self.exposureEV = exposureEV
        self.exposureCount = exposureCount
        self.opticalConfig = opticalConfig
    }
}

/// Tactile retro film camera chassis combining procedural metal/leather surfaces with native Liquid Glass controls.
public struct CameraBodyView<ViewfinderContent: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var controlState: CameraControlState
    @State private var showOpticalDrawer = false
    @State private var shutterBlackout = false
    @State private var focusPoint: CGPoint?
    @State private var focusDismissTask: Task<Void, Never>?
    @State private var blackoutTask: Task<Void, Never>?

    private let filmPresets: [RetroFilmPresetItem]
    private let onCapture: (CameraControlState) -> Void
    private let onOpenGallery: () -> Void
    private let onTapFocus: (CGPoint) -> Void
    private let viewfinderContent: () -> ViewfinderContent

    public init(
        controlState: CameraControlState = CameraControlState(),
        filmPresets: [RetroFilmPresetItem] = RetroFilmPresetItem.defaults,
        onCapture: @escaping (CameraControlState) -> Void = { _ in },
        onOpenGallery: @escaping () -> Void = {},
        onTapFocus: @escaping (CGPoint) -> Void = { _ in },
        @ViewBuilder viewfinderContent: @escaping () -> ViewfinderContent
    ) {
        let resolvedPresets = filmPresets.isEmpty ? RetroFilmPresetItem.defaults : filmPresets
        self._controlState = State(initialValue: controlState)
        self.filmPresets = resolvedPresets
        self.onCapture = onCapture
        self.onOpenGallery = onOpenGallery
        self.onTapFocus = onTapFocus
        self.viewfinderContent = viewfinderContent
    }

    private var activePreset: RetroFilmPresetItem {
        filmPresets.first(where: { $0.id == controlState.selectedFilmID }) ?? filmPresets[0]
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
            .overlay(alignment: .bottom) {
                if showOpticalDrawer {
                    OpticalDrawerView(
                        config: $controlState.opticalConfig,
                        onReset: { controlState.opticalConfig = RetroOpticalConfig() },
                        onClose: {
                            withAnimation(reduceMotion ? nil : .spring(duration: 0.28)) {
                                showOpticalDrawer = false
                            }
                        }
                    )
                    .padding(.bottom, 142)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
        }
        .onDisappear {
            focusDismissTask?.cancel()
            blackoutTask?.cancel()
        }
    }

    private var topMetalDeck: some View {
        BrushedMetalSurface()
            .frame(height: 64)
            .overlay {
                HStack(spacing: 8) {
                    GlassEffectContainer {
                        HStack(spacing: 6) {
                            Button {
                                controlState.flashSetting = controlState.flashSetting.next
                                HapticsEngine.shared.playDialDetent()
                            } label: {
                                HStack(spacing: 5) {
                                    RetroAmberLED(isActive: controlState.flashSetting != .off, size: 7)
                                    Image(systemName: controlState.flashSetting.systemImage)
                                        .font(.subheadline.weight(.semibold))
                                }
                                .frame(minWidth: 44, minHeight: 44)
                            }
                            .buttonStyle(.glass)
                            .accessibilityLabel("Flash Mode")
                            .accessibilityValue(controlState.flashSetting.label)

                            Button {
                                controlState.ratioSetting = controlState.ratioSetting.next
                                HapticsEngine.shared.playDialDetent()
                            } label: {
                                Text(controlState.ratioSetting.title)
                                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                                    .frame(minWidth: 44, minHeight: 44)
                            }
                            .buttonStyle(.glass)
                            .accessibilityLabel("Aspect Ratio")
                            .accessibilityValue(controlState.ratioSetting.title)

                            Button {
                                controlState.dateStampEnabled.toggle()
                                HapticsEngine.shared.playDialDetent()
                            } label: {
                                Image(systemName: "calendar")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(
                                        controlState.dateStampEnabled
                                            ? Color(red: 1.0, green: 0.45, blue: 0.16)
                                            : .white.opacity(0.65)
                                    )
                                    .frame(minWidth: 44, minHeight: 44)
                            }
                            .buttonStyle(.glass)
                            .accessibilityLabel("Date Stamp")
                            .accessibilityValue(controlState.dateStampEnabled ? "On" : "Off")

                            Button {
                                controlState.showGrid.toggle()
                                HapticsEngine.shared.playDialDetent()
                            } label: {
                                Image(systemName: "grid")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(controlState.showGrid ? .white : .white.opacity(0.65))
                                    .frame(minWidth: 44, minHeight: 44)
                            }
                            .buttonStyle(.glass)
                            .accessibilityLabel("Composition Grid")
                            .accessibilityValue(controlState.showGrid ? "On" : "Off")
                        }
                    }

                    Spacer()

                    FrameCounterView(count: controlState.exposureCount)
                }
                .padding(.horizontal, 12)
            }
    }

    private var viewfinderFrame: some View {
        GeometryReader { geo in
            let fittedSize = Self.fittedSize(in: geo.size, portraitAspect: controlState.ratioSetting.portraitAspect)

            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.black)

                viewfinderContent()
                    .frame(width: fittedSize.width, height: fittedSize.height)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay {
                        if controlState.showGrid {
                            RuleOfThirdsGrid()
                                .stroke(.white.opacity(0.28), lineWidth: 0.75)
                                .frame(width: fittedSize.width, height: fittedSize.height)
                        }
                    }
                    .overlay {
                        if shutterBlackout {
                            Color.black.opacity(0.85)
                                .frame(width: fittedSize.width, height: fittedSize.height)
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
                        let normalized = CGPoint(
                            x: fittedSize.width > 0 ? location.x / fittedSize.width : 0.5,
                            y: fittedSize.height > 0 ? location.y / fittedSize.height : 0.5
                        )
                        focusPoint = location
                        HapticsEngine.shared.playDialDetent()
                        onTapFocus(normalized)

                        focusDismissTask?.cancel()
                        focusDismissTask = Task { @MainActor in
                            try? await Task.sleep(for: .seconds(0.9))
                            guard !Task.isCancelled else { return }
                            focusPoint = nil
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
                ExposureDialControl(exposureEV: $controlState.exposureEV)

                Spacer()

                Button {
                    withAnimation(reduceMotion ? nil : .spring(duration: 0.32)) {
                        showOpticalDrawer.toggle()
                    }
                    HapticsEngine.shared.playDialDetent()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "slider.horizontal.3")
                        Text(activePreset.name.uppercased())
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                    }
                    .padding(.horizontal, 12)
                    .frame(minHeight: 44)
                }
                .buttonStyle(.glass)
                .accessibilityLabel("Optical Tuning and Film Stock")
                .accessibilityValue(activePreset.name)
            }
            .padding(.horizontal, 16)

            HStack(alignment: .center) {
                Button(action: onOpenGallery) {
                    Image(systemName: "photo.stack")
                        .font(.title3)
                        .foregroundStyle(.white.opacity(0.85))
                        .frame(width: 50, height: 50)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.roundedRectangle(radius: 12))
                .accessibilityLabel("Halation Gallery")

                Spacer()

                MechanicalShutterButton {
                    triggerCaptureVisual()
                    onCapture(controlState)
                }

                Spacer()

                Button {
                    cycleFilmPreset()
                } label: {
                    VStack(spacing: 2) {
                        Text("ISO")
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.6))
                        Text(activePreset.isoLabel)
                            .font(.system(size: 13, weight: .bold, design: .monospaced))
                            .foregroundStyle(Color(red: 1.0, green: 0.48, blue: 0.18))
                    }
                    .frame(width: 50, height: 50)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.roundedRectangle(radius: 12))
                .accessibilityLabel("Switch Film Stock")
                .accessibilityValue(activePreset.name)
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

    private func cycleFilmPreset() {
        guard !filmPresets.isEmpty else { return }
        let currentIndex = filmPresets.firstIndex(where: { $0.id == controlState.selectedFilmID }) ?? 0
        let nextIndex = (currentIndex + 1) % filmPresets.count
        controlState.selectedFilmID = filmPresets[nextIndex].id
        HapticsEngine.shared.playDialDetent()
    }

    private func triggerCaptureVisual() {
        controlState.exposureCount += 1
        guard !reduceMotion else { return }
        shutterBlackout = true
        blackoutTask?.cancel()
        blackoutTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(90))
            guard !Task.isCancelled else { return }
            shutterBlackout = false
        }
    }

    private static func fittedSize(in container: CGSize, portraitAspect: CGFloat) -> CGSize {
        guard container.width > 0, container.height > 0, portraitAspect > 0 else {
            return container
        }
        let containerAspect = container.width / container.height
        if containerAspect > portraitAspect {
            let h = container.height
            return CGSize(width: h * portraitAspect, height: h)
        } else {
            let w = container.width
            return CGSize(width: w, height: w / portraitAspect)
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
