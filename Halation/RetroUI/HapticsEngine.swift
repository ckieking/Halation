import CoreHaptics
import Foundation
import UIKit

@MainActor
public final class HapticsEngine {
    public static let shared = HapticsEngine()

    private var engine: CHHapticEngine?
    private var isEngineRunning = false
    private let tickGenerator = UIImpactFeedbackGenerator(style: .light)
    private let shutterFallback = UIImpactFeedbackGenerator(style: .heavy)

    private init() {}

    public func playShutterClick() {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else {
            shutterFallback.impactOccurred(intensity: 0.9)
            return
        }

        guard let activeEngine = ensureRunningEngine() else {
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
            let player = try activeEngine.makePlayer(with: pattern)
            try player.start(atTime: CHHapticTimeImmediate)
        } catch {
            isEngineRunning = false
            shutterFallback.impactOccurred(intensity: 0.9)
        }
    }

    public func playDialDetent() {
        tickGenerator.impactOccurred(intensity: 0.6)
    }

    private func ensureRunningEngine() -> CHHapticEngine? {
        if engine == nil {
            guard let created = try? CHHapticEngine() else { return nil }
            created.stoppedHandler = { [weak self] _ in
                Task { @MainActor in
                    self?.isEngineRunning = false
                }
            }
            created.resetHandler = { [weak self] in
                Task { @MainActor in
                    guard let self, let current = self.engine else { return }
                    do {
                        try current.start()
                        self.isEngineRunning = true
                    } catch {
                        self.isEngineRunning = false
                    }
                }
            }
            engine = created
        }

        guard let engine else { return nil }
        if !isEngineRunning {
            do {
                try engine.start()
                isEngineRunning = true
            } catch {
                isEngineRunning = false
                return nil
            }
        }
        return engine
    }
}
