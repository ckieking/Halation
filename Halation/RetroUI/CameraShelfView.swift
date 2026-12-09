import SwiftUI

public struct RetroCameraShelfItem: Equatable, Identifiable, Sendable {
    public let id: String
    public let name: String
    public let formatBadge: String
    public let lensBadge: String
    public let filmStockID: String
    public let defaultRatio: RetroRatioSetting
    public let topPlateColor: Color
    public let accentColor: Color
    public let defaultOptical: RetroOpticalConfig

    public init(
        id: String,
        name: String,
        formatBadge: String,
        lensBadge: String,
        filmStockID: String,
        defaultRatio: RetroRatioSetting,
        topPlateColor: Color,
        accentColor: Color,
        defaultOptical: RetroOpticalConfig
    ) {
        self.id = id
        self.name = name
        self.formatBadge = formatBadge
        self.lensBadge = lensBadge
        self.filmStockID = filmStockID
        self.defaultRatio = defaultRatio
        self.topPlateColor = topPlateColor
        self.accentColor = accentColor
        self.defaultOptical = defaultOptical
    }

    public static let defaults: [RetroCameraShelfItem] = [
        RetroCameraShelfItem(
            id: "t2_titanium",
            name: "T2 Titanium",
            formatBadge: "135",
            lensBadge: "38mm f/2.8",
            filmStockID: "cine_800t",
            defaultRatio: .ratio3x2,
            topPlateColor: Color(red: 0.22, green: 0.20, blue: 0.18),
            accentColor: Color(red: 1.0, green: 0.44, blue: 0.16),
            defaultOptical: RetroOpticalConfig(
                halationIntensity: 0.78,
                halationRadius: 0.022,
                grainAmount: 0.24,
                grainSize: 1.10,
                vignetteAmount: 0.28,
                chromaticAberration: 0.16,
                leakOption: .off
            )
        ),
        RetroCameraShelfItem(
            id: "gr28",
            name: "GR28",
            formatBadge: "135",
            lensBadge: "28mm f/2.8",
            filmStockID: "mono_400",
            defaultRatio: .ratio3x2,
            topPlateColor: Color(red: 0.11, green: 0.115, blue: 0.125),
            accentColor: Color(red: 0.32, green: 0.86, accentBlue: 0.52),
            defaultOptical: RetroOpticalConfig(
                halationIntensity: 0.24,
                halationRadius: 0.014,
                grainAmount: 0.44,
                grainSize: 1.35,
                vignetteAmount: 0.36,
                chromaticAberration: 0.04,
                leakOption: .off
            )
        ),
        RetroCameraShelfItem(
            id: "quick_400",
            name: "Quick 400",
            formatBadge: "135",
            lensBadge: "32mm f/10",
            filmStockID: "emerald_200",
            defaultRatio: .ratio3x2,
            topPlateColor: Color(red: 0.10, green: 0.21, blue: 0.16),
            accentColor: Color(red: 1.0, green: 0.56, blue: 0.18),
            defaultOptical: RetroOpticalConfig(
                halationIntensity: 0.45,
                halationRadius: 0.018,
                grainAmount: 0.38,
                grainSize: 1.45,
                vignetteAmount: 0.42,
                chromaticAberration: 0.38,
                leakOption: .subtle
            )
        ),
        RetroCameraShelfItem(
            id: "h500",
            name: "H500",
            formatBadge: "120",
            lensBadge: "80mm f/2.8",
            filmStockID: "daylight_400",
            defaultRatio: .ratio1x1,
            topPlateColor: Color(red: 0.24, green: 0.25, blue: 0.27),
            accentColor: Color(red: 0.96, green: 0.68, blue: 0.24),
            defaultOptical: RetroOpticalConfig(
                halationIntensity: 0.35,
                halationRadius: 0.015,
                grainAmount: 0.18,
                grainSize: 0.95,
                vignetteAmount: 0.22,
                chromaticAberration: 0.10,
                leakOption: .off
            )
        ),
        RetroCameraShelfItem(
            id: "sx70",
            name: "SX-70",
            formatBadge: "INST",
            lensBadge: "116mm f/8",
            filmStockID: "daylight_400",
            defaultRatio: .ratio1x1,
            topPlateColor: Color(red: 0.26, green: 0.21, blue: 0.16),
            accentColor: Color(red: 1.0, green: 0.42, blue: 0.16),
            defaultOptical: RetroOpticalConfig(
                halationIntensity: 0.62,
                halationRadius: 0.028,
                grainAmount: 0.20,
                grainSize: 1.20,
                vignetteAmount: 0.30,
                chromaticAberration: 0.28,
                leakOption: .off
            )
        )
    ]
}

private extension Color {
    init(red: Double, green: Double, accentBlue: Double) {
        self.init(red: red, green: green, blue: accentBlue)
    }
}

/// Camera shelf sheet presenting all camera bodies first, with advanced optical tuning tucked inside.
public struct CameraShelfView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var showOpticalLab = false

    public let cameras: [RetroCameraShelfItem]
    @Binding public var selectedCameraID: String
    @Binding public var opticalConfig: RetroOpticalConfig
    public let onSelectCamera: (RetroCameraShelfItem) -> Void

    private let columns = [
        GridItem(.adaptive(minimum: 152, maximum: 200), spacing: 12)
    ]

    public init(
        cameras: [RetroCameraShelfItem] = RetroCameraShelfItem.defaults,
        selectedCameraID: Binding<String>,
        opticalConfig: Binding<RetroOpticalConfig>,
        onSelectCamera: @escaping (RetroCameraShelfItem) -> Void
    ) {
        self.cameras = cameras.isEmpty ? RetroCameraShelfItem.defaults : cameras
        self._selectedCameraID = selectedCameraID
        self._opticalConfig = opticalConfig
        self.onSelectCamera = onSelectCamera
    }

    private var activeCamera: RetroCameraShelfItem {
        cameras.first(where: { $0.id == selectedCameraID }) ?? cameras[0]
    }

    public var body: some View {
        NavigationStack {
            ZStack {
                PebbledLeatherSurface()
                    .ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 16) {
                        LazyVGrid(columns: columns, spacing: 12) {
                            ForEach(cameras) { camera in
                                cameraCard(camera)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 12)

                        if showOpticalLab {
                            OpticalDrawerView(
                                config: $opticalConfig,
                                onReset: {
                                    opticalConfig = activeCamera.defaultOptical
                                },
                                onClose: {
                                    withAnimation(.spring(duration: 0.28)) {
                                        showOpticalLab = false
                                    }
                                }
                            )
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                        } else {
                            Button {
                                withAnimation(.spring(duration: 0.28)) {
                                    showOpticalLab = true
                                }
                                HapticsEngine.shared.playDialDetent()
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: "slider.horizontal.3")
                                    Text("Customize \(activeCamera.name) Optics")
                                        .font(.system(size: 13, weight: .semibold, design: .monospaced))
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                            }
                            .buttonStyle(.glass)
                            .padding(.horizontal, 16)
                            .accessibilityLabel("Customize Optics for \(activeCamera.name)")
                        }
                    }
                    .padding(.bottom, 24)
                }
            }
            .navigationTitle("Cameras")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
    }

    private func cameraCard(_ camera: RetroCameraShelfItem) -> some View {
        let isSelected = (camera.id == activeCamera.id)

        return Button {
            selectedCameraID = camera.id
            onSelectCamera(camera)
            HapticsEngine.shared.playDialDetent()
            if !showOpticalLab {
                dismiss()
            }
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(camera.formatBadge)
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(.black.opacity(0.45)))
                        .foregroundStyle(camera.accentColor)

                    Spacer()

                    RetroAmberLED(isActive: isSelected, size: 8)
                }

                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(camera.topPlateColor)
                    .frame(height: 36)
                    .overlay {
                        HStack {
                            Circle()
                                .fill(Color.black.opacity(0.65))
                                .frame(width: 20, height: 20)
                                .overlay {
                                    Circle()
                                        .stroke(.white.opacity(0.28), lineWidth: 1)
                                }
                            Spacer()
                            RoundedRectangle(cornerRadius: 2)
                                .fill(.white.opacity(0.18))
                                .frame(width: 14, height: 8)
                        }
                        .padding(.horizontal, 10)
                    }

                VStack(alignment: .leading, spacing: 2) {
                    Text(camera.name)
                        .font(.system(size: 14, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white)
                    Text(camera.lensBadge)
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.68))
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color.white.opacity(isSelected ? 0.12 : 0.05))
                    .overlay {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(
                                isSelected ? camera.accentColor : Color.white.opacity(0.12),
                                lineWidth: isSelected ? 1.5 : 1
                            )
                    }
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(camera.name)
        .accessibilityValue("\(camera.formatBadge), \(camera.lensBadge)\(isSelected ? ", Selected" : "")")
    }
}
