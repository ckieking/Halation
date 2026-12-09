import SwiftUI

/// Procedural dark anodized brushed-metal surface with subtle horizontal grain and chamfered edge highlights.
public struct BrushedMetalSurface: View {
    public let baseColor: Color

    public init(baseColor: Color = Color(red: 0.14, green: 0.145, blue: 0.16)) {
        self.baseColor = baseColor
    }

    public var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    baseColor.opacity(0.95),
                    Color(red: 0.08, green: 0.085, blue: 0.095),
                    baseColor.opacity(0.85)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            Canvas { context, size in
                let step: CGFloat = 2.0
                var y: CGFloat = 0
                var index = 0
                while y < size.height {
                    let opacity = (index % 3 == 0) ? 0.045 : 0.02
                    let rect = CGRect(x: 0, y: y, width: size.width, height: 1)
                    context.fill(Path(rect), with: .color(.white.opacity(opacity)))
                    y += step
                    index += 1
                }
            }
            .allowsHitTesting(false)
        }
        .drawingGroup()
        .overlay(alignment: .top) {
            Rectangle()
                .fill(.white.opacity(0.14))
                .frame(height: 1)
        }
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(.black.opacity(0.65))
                .frame(height: 1)
        }
    }
}

/// Procedural pebbled black leather texture for the lower camera grip.
public struct PebbledLeatherSurface: View {
    public init() {}

    public var body: some View {
        ZStack {
            Color(red: 0.06, green: 0.06, blue: 0.068)

            Canvas { context, size in
                let cellSize: CGFloat = 8
                let cols = Int(ceil(size.width / cellSize))
                let rows = Int(ceil(size.height / cellSize))

                for row in 0..<rows {
                    let offsetX: CGFloat = (row % 2 == 0) ? 0 : cellSize * 0.5
                    for col in -1..<cols {
                        let hash = ((row * 73856093) ^ (col * 19349663)) & 0xFF
                        let brightness = 0.05 + Double(hash) / 255.0 * 0.06
                        let x = CGFloat(col) * cellSize + offsetX
                        let y = CGFloat(row) * cellSize
                        let pebble = CGRect(x: x + 1, y: y + 1, width: cellSize - 2, height: cellSize - 2)
                        context.fill(
                            Path(ellipseIn: pebble),
                            with: .color(.white.opacity(brightness))
                        )
                    }
                }
            }
            .allowsHitTesting(false)
        }
        .drawingGroup()
    }
}

/// Retro glowing amber-red LED indicator echoing halation glow.
public struct RetroAmberLED: View {
    public let isActive: Bool
    public let size: CGFloat

    public init(isActive: Bool, size: CGFloat = 8) {
        self.isActive = isActive
        self.size = size
    }

    public var body: some View {
        Circle()
            .fill(
                isActive
                    ? Color(red: 1.0, green: 0.36, blue: 0.12)
                    : Color(red: 0.25, green: 0.14, blue: 0.12)
            )
            .frame(width: size, height: size)
            .overlay {
                Circle()
                    .stroke(.black.opacity(0.6), lineWidth: 1)
            }
            .shadow(
                color: isActive ? Color(red: 1.0, green: 0.30, blue: 0.08).opacity(0.85) : .clear,
                radius: isActive ? 5 : 0
            )
    }
}

/// Mechanical film exposure counter window.
public struct FrameCounterView: View {
    public let count: Int

    public init(count: Int) {
        self.count = count
    }

    public var body: some View {
        Text(String(format: "%03d", max(0, count)))
            .font(.system(size: 13, weight: .bold, design: .monospaced))
            .foregroundStyle(Color(red: 1.0, green: 0.45, blue: 0.16))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(Color.black.opacity(0.88))
                    .overlay {
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .stroke(.white.opacity(0.15), lineWidth: 1)
                    }
            )
            .accessibilityLabel("Exposure Counter")
            .accessibilityValue("\(max(0, count))")
    }
}
