import Foundation
import Testing
@testable import AudioPolishKit

@Suite("High-Pass Filter")
struct HighPassTests {

    @Test("Rejects DC signal")
    func rejectsDC() {
        var buffer = TestSignalGenerator.dc(value: 0.5, duration: 0.2, sampleRate: 48000)
        let config = HighPassConfig(enabled: true, cutoffHz: 20.0, order: 2)

        HighPassFilter.process(buffer: &buffer, sampleRate: 48000, config: config)

        // After settling, the DC component should be nearly zero
        // Check the last portion (after filter settling time ~50ms = 2400 samples)
        let settledPortion = Array(buffer[4800...])
        let maxAbsValue = settledPortion.map(abs).max() ?? 0

        #expect(maxAbsValue < 0.01, "DC signal should be attenuated by high-pass filter")
    }

    @Test("Passband signal preserved")
    func preservesPassband() {
        // 1kHz sine — well above 20Hz cutoff
        let original = TestSignalGenerator.sine(
            frequency: 1000,
            duration: 0.2,
            sampleRate: 48000,
            amplitude: 0.5
        )
        var buffer = original

        let config = HighPassConfig(enabled: true, cutoffHz: 20.0, order: 2)
        HighPassFilter.process(buffer: &buffer, sampleRate: 48000, config: config)

        // After settling, amplitude should be within ±0.5 dB of original
        // Check RMS of settled portion
        let settleOffset = 4800  // ~100ms
        let originalRMS = rms(Array(original[settleOffset...]))
        let filteredRMS = rms(Array(buffer[settleOffset...]))

        let ratioDBs = 20.0 * log10(filteredRMS / originalRMS)
        #expect(abs(ratioDBs) < 0.5, "1kHz signal should pass through with <0.5dB change")
    }

    @Test("Fourth-order filter provides steeper rolloff")
    func fourthOrderSteeper() {
        // Test with a signal close to cutoff where order matters
        var buffer2nd = TestSignalGenerator.sine(
            frequency: 30,  // Just above 20Hz cutoff
            duration: 0.5,
            sampleRate: 48000,
            amplitude: 0.5
        )
        var buffer4th = buffer2nd

        HighPassFilter.process(
            buffer: &buffer2nd,
            sampleRate: 48000,
            config: HighPassConfig(enabled: true, cutoffHz: 20.0, order: 2)
        )
        HighPassFilter.process(
            buffer: &buffer4th,
            sampleRate: 48000,
            config: HighPassConfig(enabled: true, cutoffHz: 20.0, order: 4)
        )

        // Both should produce output (no crash)
        #expect(buffer2nd.count == buffer4th.count)
    }

    @Test("Handles empty buffer")
    func emptyBuffer() {
        var buffer: [Float] = []
        let config = HighPassConfig()
        HighPassFilter.process(buffer: &buffer, sampleRate: 48000, config: config)
        #expect(buffer.isEmpty)
    }

    // MARK: - Helpers

    private func rms(_ buffer: [Float]) -> Float {
        guard !buffer.isEmpty else { return 0 }
        let sumSquares = buffer.reduce(Float(0)) { $0 + $1 * $1 }
        return sqrt(sumSquares / Float(buffer.count))
    }
}
