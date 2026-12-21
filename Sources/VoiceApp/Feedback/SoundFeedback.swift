import AppKit
import Foundation
import VoiceCore

@MainActor
final class SoundFeedback {
    private let cues: [SoundCue: Data]
    private var activeSound: NSSound?

    init() {
        self.cues = [
            .start: Self.makeToneWAV(frequencies: [660, 880], durationMs: 42, gain: 0.08),
            .stop: Self.makeToneWAV(frequencies: [700, 520], durationMs: 38, gain: 0.07),
            .done: Self.makeToneWAV(frequencies: [784, 1046], durationMs: 48, gain: 0.07),
            .error: Self.makeToneWAV(frequencies: [320, 260], durationMs: 55, gain: 0.09)
        ]
    }

    func play(_ cue: SoundCue) {
        guard let data = cues[cue], let sound = NSSound(data: data) else { return }
        activeSound?.stop()
        activeSound = sound
        sound.play()
    }

    private static func makeToneWAV(frequencies: [Double], durationMs: Double, gain: Float) -> Data {
        let sampleRate = 24_000
        let count = max(1, Int(Double(sampleRate) * (durationMs / 1000.0)))
        var samples = [Float](repeating: 0, count: count)
        let fStart = frequencies.first ?? 440
        let fEnd = frequencies.last ?? fStart
        var phase = 0.0

        for i in 0..<count {
            let t = Double(i) / Double(max(1, count - 1))
            let freq = fStart + (fEnd - fStart) * t
            phase += 2.0 * .pi * freq / Double(sampleRate)
            // Hann window avoids audible clicks in ultra-short cues.
            let window = 0.5 * (1.0 - cos(2.0 * .pi * t))
            samples[i] = Float(sin(phase) * window) * gain
        }

        return WAVEncoder.encodeWAV(samples: samples, sampleRate: sampleRate)
    }
}
