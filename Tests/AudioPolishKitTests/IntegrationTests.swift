import Testing
@testable import AudioPolishKit

@Suite("Integration Tests")
struct IntegrationTests {

    @Test("Full chain processes sine correctly")
    func fullChainSine() {
        let sampleRate = 48000
        let buffer = TestSignalGenerator.sine(
            frequency: 440,
            duration: 2.0,
            sampleRate: sampleRate,
            amplitude: 0.5
        )

        let polisher = AudioPolisher(config: .broadcast)
        let result = polisher.polish(buffer: buffer, sampleRate: sampleRate)

        // Output should exist and be same length
        #expect(result.buffer.count == buffer.count)
        #expect(result.sampleRate == sampleRate)

        // Diagnostics should be populated
        #expect(result.diagnostics.processingTimeMs > 0)
        #expect(result.diagnostics.inputPeakDB.isFinite)
        #expect(result.diagnostics.outputPeakDB.isFinite)
    }

    @Test("Disabled config produces passthrough")
    func disabledPassthrough() {
        let buffer = TestSignalGenerator.sine(
            frequency: 440,
            duration: 0.1,
            sampleRate: 48000,
            amplitude: 0.5
        )

        let polisher = AudioPolisher(config: .disabled)
        let result = polisher.polish(buffer: buffer, sampleRate: 48000)

        // Output should be identical to input
        #expect(result.buffer.count == buffer.count)
        for i in 0..<buffer.count {
            #expect(result.buffer[i] == buffer[i],
                    "Disabled config should produce bit-identical output")
        }
    }

    @Test("Polish with splice points")
    func polishWithSplicePoints() {
        let sampleRate = 48000
        let (buffer, splice) = TestSignalGenerator.splicedSines(
            frequency: 440,
            duration: 0.5,
            sampleRate: sampleRate
        )

        let polisher = AudioPolisher(config: .broadcast)
        let result = polisher.polish(
            buffer: buffer,
            sampleRate: sampleRate,
            splicePoints: [splice]
        )

        #expect(result.buffer.count == buffer.count)
        #expect(result.diagnostics.processingTimeMs > 0)
    }

    @Test("Polish and assemble segments")
    func polishAndAssemble() {
        let sampleRate = 48000

        let segments = [
            AudioSegment(
                samples: TestSignalGenerator.sine(
                    frequency: 440, duration: 0.5, sampleRate: sampleRate,
                    amplitude: 0.3, dcOffset: 0.02
                ),
                startTime: 0,
                originalDuration: 0.5,
                metadata: SegmentMetadata(speakerID: "speaker1", segmentIndex: 0)
            ),
            AudioSegment(
                samples: TestSignalGenerator.sine(
                    frequency: 880, duration: 0.5, sampleRate: sampleRate,
                    amplitude: 0.4, dcOffset: -0.01
                ),
                startTime: 0.5,
                originalDuration: 0.5,
                metadata: SegmentMetadata(speakerID: "speaker1", segmentIndex: 1)
            ),
            AudioSegment(
                samples: TestSignalGenerator.sine(
                    frequency: 660, duration: 0.5, sampleRate: sampleRate,
                    amplitude: 0.2, dcOffset: 0.03
                ),
                startTime: 1.0,
                originalDuration: 0.5,
                metadata: SegmentMetadata(speakerID: "speaker2", segmentIndex: 2)
            ),
        ]

        let polisher = AudioPolisher(config: .broadcast)
        let result = polisher.polishAndAssemble(segments: segments, sampleRate: sampleRate)

        // Should produce a 1.5 second buffer
        let expectedLength = Int(1.5 * Double(sampleRate))
        #expect(result.buffer.count == expectedLength)
        #expect(result.sampleRate == sampleRate)
        #expect(result.diagnostics.processingTimeMs > 0)
    }

    @Test("Measure only (no processing)")
    func measureOnly() {
        let buffer = TestSignalGenerator.sine(
            frequency: 440,
            duration: 2.0,
            sampleRate: 48000,
            amplitude: 0.5
        )

        let polisher = AudioPolisher(config: .broadcast)
        let diag = polisher.measure(buffer: buffer, sampleRate: 48000)

        #expect(diag.inputPeakDB.isFinite)
        #expect(diag.inputLUFS.isFinite)
        #expect(diag.clicksDetected == 0)
        #expect(!diag.limiterEngaged)
        #expect(diag.processingTimeMs > 0)
    }

    @Test("Config update is reflected")
    func configUpdate() {
        let polisher = AudioPolisher(config: .broadcast)

        let buffer = TestSignalGenerator.sine(
            frequency: 440,
            duration: 0.1,
            sampleRate: 48000,
            amplitude: 0.5
        )

        // Polish with broadcast config
        let result1 = polisher.polish(buffer: buffer, sampleRate: 48000)

        // Update to disabled
        polisher.updateConfig(.disabled)
        let result2 = polisher.polish(buffer: buffer, sampleRate: 48000)

        // Disabled should produce identical output to input
        for i in 0..<buffer.count {
            #expect(result2.buffer[i] == buffer[i])
        }

        // Broadcast should have modified the buffer
        var anyDifferent = false
        for i in 0..<buffer.count {
            if result1.buffer[i] != buffer[i] {
                anyDifferent = true
                break
            }
        }
        #expect(anyDifferent, "Broadcast config should modify the signal")
    }

    @Test("Streaming preset uses higher LUFS target")
    func streamingPreset() {
        let config = PolishConfig.streaming
        #expect(config.loudness.targetLUFS == -16.0)
        #expect(config.limiter.kneeDB == -6.0)
    }

    @Test("Transparent preset disables loudness and high-pass")
    func transparentPreset() {
        let config = PolishConfig.transparent
        #expect(config.dcOffset.enabled)
        #expect(config.declick.enabled)
        #expect(!config.crossfade.enabled)
        #expect(!config.loudness.enabled)
        #expect(!config.highPass.enabled)
        #expect(config.limiter.enabled)
    }

    @Test("Empty buffer handled gracefully")
    func emptyBufferGraceful() {
        let polisher = AudioPolisher(config: .broadcast)

        let result1 = polisher.polish(buffer: [], sampleRate: 48000)
        #expect(result1.buffer.isEmpty)

        let result2 = polisher.polishAndAssemble(segments: [], sampleRate: 48000)
        #expect(result2.buffer.isEmpty)
    }

    @Test("Click detection + repair in full chain")
    func fullChainWithClicks() {
        let sampleRate = 48000
        var buffer = TestSignalGenerator.sine(
            frequency: 440,
            duration: 1.0,
            sampleRate: sampleRate,
            amplitude: 0.1
        )

        // Insert some clicks
        TestSignalGenerator.insertClick(into: &buffer, at: 10000, amplitude: 0.8)
        TestSignalGenerator.insertClick(into: &buffer, at: 30000, amplitude: 0.9)

        let polisher = AudioPolisher(config: .broadcast)
        let result = polisher.polish(buffer: buffer, sampleRate: sampleRate)

        #expect(result.diagnostics.clicksDetected >= 2)
        #expect(result.diagnostics.clicksRepaired >= 2)
    }
}
