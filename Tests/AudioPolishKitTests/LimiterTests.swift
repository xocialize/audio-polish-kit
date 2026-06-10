import Foundation
import Testing
@testable import AudioPolishKit

@Suite("Soft Limiter")
struct LimiterTests {

    @Test("Caps peak at ceiling")
    func capsAtCeiling() {
        // Sine at 0 dBFS (amplitude 1.0) — exceeds -1 dBFS ceiling
        var buffer = TestSignalGenerator.sine(
            frequency: 440,
            duration: 0.1,
            sampleRate: 48000,
            amplitude: 1.0
        )

        let config = LimiterConfig(enabled: true, ceilingDB: -1.0, kneeDB: -3.0, releaseMs: 50.0)
        let result = SoftLimiter.process(buffer: &buffer, config: config)

        #expect(result.engaged, "Limiter should engage for 0 dBFS signal")

        // Output peak should be at or below ceiling
        let outputPeak = buffer.map(abs).max() ?? 0
        let ceilingLinear = pow(10.0, Float(-1.0) / 20.0)
        #expect(outputPeak <= ceilingLinear + 1e-6,
                "Output peak should not exceed ceiling")
    }

    @Test("Passthrough for quiet signal")
    func passthroughQuiet() {
        // Signal well below knee threshold
        let original = TestSignalGenerator.sine(
            frequency: 440,
            duration: 0.1,
            sampleRate: 48000,
            amplitude: 0.1  // About -20 dBFS
        )
        var buffer = original

        let config = LimiterConfig(enabled: true, ceilingDB: -1.0, kneeDB: -3.0, releaseMs: 50.0)
        let result = SoftLimiter.process(buffer: &buffer, config: config)

        #expect(!result.engaged, "Limiter should not engage for quiet signal")

        // Output should be identical to input
        for i in 0..<buffer.count {
            #expect(buffer[i] == original[i], "Quiet signal should pass through unchanged")
        }
    }

    @Test("Soft knee provides gradual compression")
    func softKneeGradual() {
        // Signal that crosses the knee threshold
        var buffer = TestSignalGenerator.sine(
            frequency: 440,
            duration: 0.1,
            sampleRate: 48000,
            amplitude: 0.8  // About -2 dBFS, above knee (-3 dBFS)
        )

        let config = LimiterConfig(enabled: true, ceilingDB: -1.0, kneeDB: -3.0, releaseMs: 50.0)
        let result = SoftLimiter.process(buffer: &buffer, config: config)

        #expect(result.engaged, "Limiter should engage")

        // Verify compression is soft (output peak < input peak but > 0)
        let outputPeak = buffer.map(abs).max() ?? 0
        #expect(outputPeak > 0.1, "Output should not be zeroed")
        #expect(outputPeak < 0.8, "Output should be compressed below input peak")
    }

    @Test("Handles empty buffer")
    func emptyBuffer() {
        var buffer: [Float] = []
        let config = LimiterConfig()
        let result = SoftLimiter.process(buffer: &buffer, config: config)
        #expect(!result.engaged)
    }

    @Test("Hard ceiling enforced even with extreme input")
    func hardCeiling() {
        var buffer = TestSignalGenerator.sine(
            frequency: 440,
            duration: 0.1,
            sampleRate: 48000,
            amplitude: 5.0  // Way above 0 dBFS
        )

        let config = LimiterConfig(enabled: true, ceilingDB: -1.0, kneeDB: -3.0, releaseMs: 50.0)
        SoftLimiter.process(buffer: &buffer, config: config)

        let ceilingLinear = pow(10.0, Float(-1.0) / 20.0)
        let outputPeak = buffer.map(abs).max() ?? 0
        #expect(outputPeak <= ceilingLinear + 1e-6,
                "Hard ceiling must never be exceeded")
    }
}
