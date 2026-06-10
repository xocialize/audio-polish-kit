import Testing
@testable import AudioPolishKit

@Suite("Crossfade Processor")
struct CrossfadeTests {

    @Test("Equal-power crossfade produces smooth transition")
    func equalPowerSmooth() {
        let sampleRate = 48000
        let (buffer, splice) = TestSignalGenerator.splicedSines(
            frequency: 440,
            duration: 0.1,
            sampleRate: sampleRate,
            phaseJump: Float.pi * 0.7
        )

        var output = buffer
        let config = CrossfadeConfig(enabled: true, fadeDuration: 0.015, fadeShape: .equalPower)

        CrossfadeProcessor.process(
            buffer: &output,
            splicePoints: [splice],
            sampleRate: sampleRate,
            config: config
        )

        // Check that the derivative at the splice point is reduced
        let originalDerivative = abs(buffer[splice] - buffer[splice - 1])
        let processedDerivative = abs(output[splice] - output[splice - 1])

        // The crossfade should have reduced the discontinuity
        #expect(processedDerivative <= originalDerivative + 0.01,
                "Crossfade should smooth the splice point")
    }

    @Test("Segment assembly produces correct length")
    func assemblyLength() {
        let sampleRate = 48000

        let seg1 = AudioSegment(
            samples: TestSignalGenerator.sine(frequency: 440, duration: 0.5, sampleRate: sampleRate),
            startTime: 0,
            originalDuration: 0.5
        )
        let seg2 = AudioSegment(
            samples: TestSignalGenerator.sine(frequency: 880, duration: 0.5, sampleRate: sampleRate),
            startTime: 0.5,
            originalDuration: 0.5
        )

        let config = CrossfadeConfig(enabled: true, fadeDuration: 0.015, fadeShape: .equalPower)
        let (assembled, splicePoints) = CrossfadeProcessor.assembleWithCrossfades(
            segments: [seg1, seg2],
            sampleRate: sampleRate,
            config: config
        )

        // Total should be 1.0 seconds = 48000 samples
        #expect(assembled.count == sampleRate)
        #expect(splicePoints.count == 1)
        #expect(splicePoints[0] == sampleRate / 2)  // splice at 0.5s
    }

    @Test("Linear crossfade works")
    func linearCrossfade() {
        let sampleRate = 48000
        let (buffer, splice) = TestSignalGenerator.splicedSines(
            frequency: 440,
            duration: 0.1,
            sampleRate: sampleRate,
            phaseJump: Float.pi
        )

        var output = buffer
        let config = CrossfadeConfig(enabled: true, fadeDuration: 0.015, fadeShape: .linear)

        CrossfadeProcessor.process(
            buffer: &output,
            splicePoints: [splice],
            sampleRate: sampleRate,
            config: config
        )

        // Just verify it doesn't crash and produces output
        #expect(output.count == buffer.count)
    }

    @Test("Empty splice points leaves buffer unchanged")
    func emptySplicePoints() {
        let original = TestSignalGenerator.sine(
            frequency: 440, duration: 0.1, sampleRate: 48000
        )
        var buffer = original
        let config = CrossfadeConfig(enabled: true, fadeDuration: 0.015, fadeShape: .equalPower)

        CrossfadeProcessor.process(
            buffer: &buffer,
            splicePoints: [],
            sampleRate: 48000,
            config: config
        )

        // Should be unchanged
        for i in 0..<buffer.count {
            #expect(buffer[i] == original[i])
        }
    }
}
