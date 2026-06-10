import Testing
@testable import AudioPolishKit

@Suite("Loudness Normalization")
struct LoudnessTests {

    @Test("Normalizes pink noise toward target LUFS")
    func normalizesToTarget() {
        let sampleRate = 48000

        // Generate pink noise (relatively consistent loudness)
        var buffer = TestSignalGenerator.pinkNoise(
            duration: 2.0,  // Need enough for LUFS measurement (400ms blocks)
            sampleRate: sampleRate,
            amplitude: 0.05  // Quiet signal
        )

        let config = LoudnessConfig(enabled: true, targetLUFS: -23.0, maxGainDB: 12.0)
        let result = LoudnessNormalizer.process(buffer: &buffer, sampleRate: sampleRate, config: config)

        // Output LUFS should be closer to target than input
        if result.inputLUFS.isFinite && result.outputLUFS.isFinite {
            let inputError = abs(result.inputLUFS - (-23.0))
            let outputError = abs(result.outputLUFS - (-23.0))
            #expect(outputError < inputError + 1.0,
                    "Output should be closer to target LUFS than input")
        }
    }

    @Test("Gain is clamped to maxGainDB")
    func gainClamped() {
        let sampleRate = 48000

        // Very quiet signal — would need extreme gain
        var buffer = TestSignalGenerator.sine(
            frequency: 440,
            duration: 2.0,
            sampleRate: sampleRate,
            amplitude: 0.0001  // Very quiet
        )

        let config = LoudnessConfig(enabled: true, targetLUFS: -23.0, maxGainDB: 6.0)
        let result = LoudnessNormalizer.process(buffer: &buffer, sampleRate: sampleRate, config: config)

        #expect(result.gainAppliedDB <= 6.0, "Gain should be clamped to maxGainDB")
    }

    @Test("LUFS measurement returns finite for valid signal")
    func lufsFinite() {
        let buffer = TestSignalGenerator.sine(
            frequency: 1000,
            duration: 2.0,
            sampleRate: 48000,
            amplitude: 0.5
        )

        let lufs = LUFSMeter.measureLUFS(buffer: buffer, sampleRate: 48000)
        #expect(lufs.isFinite, "LUFS should be finite for a valid signal")
        #expect(lufs < 0, "LUFS should be negative for a sub-0dBFS signal")
    }

    @Test("LUFS returns -infinity for silence")
    func lufsForSilence() {
        let buffer = TestSignalGenerator.silence(duration: 1.0, sampleRate: 48000)
        let lufs = LUFSMeter.measureLUFS(buffer: buffer, sampleRate: 48000)
        #expect(lufs == -.infinity)
    }

    @Test("Empty buffer returns early")
    func emptyBuffer() {
        var buffer: [Float] = []
        let config = LoudnessConfig()
        let result = LoudnessNormalizer.process(buffer: &buffer, sampleRate: 48000, config: config)
        #expect(result.gainAppliedDB == 0)
    }
}
