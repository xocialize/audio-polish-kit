import Testing
@testable import AudioPolishKit

@Suite("DC Offset Removal")
struct DCOffsetTests {

    @Test("Removes DC offset from sine with bias")
    func removesDCOffset() {
        var buffer = TestSignalGenerator.sine(
            frequency: 440,
            duration: 0.1,
            sampleRate: 48000,
            amplitude: 0.5,
            dcOffset: 0.05
        )

        let removed = DCOffsetRemoval.process(buffer: &buffer)

        // Verify the removed offset is approximately 0.05
        #expect(abs(removed - 0.05) < 0.001)

        // Verify output mean is near zero
        let mean = buffer.reduce(0, +) / Float(buffer.count)
        #expect(abs(mean) < 1e-6)
    }

    @Test("Passthrough for clean signal (zero DC offset)")
    func passthroughClean() {
        let original = TestSignalGenerator.sine(
            frequency: 440,
            duration: 0.1,
            sampleRate: 48000,
            amplitude: 0.5,
            dcOffset: 0
        )
        var buffer = original

        DCOffsetRemoval.process(buffer: &buffer)

        // Output should be nearly identical to input
        // (mean of a full-cycle sine is ~0, so minimal change)
        for i in 0..<buffer.count {
            #expect(abs(buffer[i] - original[i]) < 1e-4)
        }
    }

    @Test("Handles empty buffer")
    func emptyBuffer() {
        var buffer: [Float] = []
        let removed = DCOffsetRemoval.process(buffer: &buffer)
        #expect(removed == 0)
        #expect(buffer.isEmpty)
    }

    @Test("Removes large DC offset")
    func largeOffset() {
        var buffer = TestSignalGenerator.dc(value: 0.3, duration: 0.01, sampleRate: 48000)
        DCOffsetRemoval.process(buffer: &buffer)

        let mean = buffer.reduce(0, +) / Float(buffer.count)
        #expect(abs(mean) < 1e-6)
    }
}
