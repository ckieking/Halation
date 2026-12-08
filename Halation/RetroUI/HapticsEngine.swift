import CoreHaptics
import Foundation
import UIKit

@MainActor
public final class HapticsEngine {
    public static let shared = HapticsEngine()

    private var engine: CHHapticEngine?
    private let tickGenerator = UIImpactFeedbackGenerator(style: .light)
    private let shutterFallback = UIImpactFeedbackGenerator(style: .heavy)

    private init() {
        prepareEngineIfSupported()
    }

    public func playShutterClick() {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else {
            shutterFallback.impactOccurred(intensity: 0.9)
            return
        }

        prepareEngineIfSupported()
        guard let engine else {
            shutterFallback.impactOccurred(intensity: 0.9)
            return
        }

        do {
            let initialPress = CHHapticEvent(
                eventType: .hapticTransient,
                parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.95),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.85)
                ],
                relativeTime: 0
            )
            let mirrorReturn = CHHapticEvent(
                eventType: .hapticTransient,
                parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.55),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.45)
                ],
                relativeTime: 0.045
            )
            let pattern = try CHHapticPattern(events: [initialPress, mirrorReturn], parameters: [])
            let player = try engine.makePlayer(with: pattern)
            try player.start(atTime: CHHapticTimeImmediate)
        } catch {
            shutterFallback.impactOccurred(intensity: 0.9)
        }
    }

    public func playDialDetent() {
        tickGenerator.impactOccurred(intensity: 0.6)
    }

    private func prepareEngineIfSupported() {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return }
        if engine == nil {
            engine = try? CHHapticEngine()
            engine?.stoppedHandler = { [weak self] _ in
                Task { @MainActor in
                    self?.engine = nil
                }
            }
        }
        try? engine?.start()
    }
}
