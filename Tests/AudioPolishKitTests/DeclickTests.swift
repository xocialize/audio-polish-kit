import Testing
@testable import AudioPolishKit

@Suite("De-click Processor")
struct DeclickTests {

    @Test("Detects and repairs single-sample click")
    func detectsSingleClick() {
        var buffer = TestSignalGenerator.sine(
            frequency: 440,
            duration: 0.1,
            sampleRate: 48000,
            amplitude: 0.1
        )

        // Insert a large spike
        let clickPos = buffer.count / 2
        TestSignalGenerator.insertClick(into: &buffer, at: clickPos, amplitude: 1.0, width: 1)

        let config = DeclickConfig(enabled: true, threshold: 8.0, rmsWindowSize: 128, maxClickWidth: 8)
        let result = DeclickProcessor.process(buffer: &buffer, config: config)

        #expect(result.clicksDetected >= 1)
        #expect(result.clicksRepaired >= 1)

        // The spike should be removed — value should be close to interpolated sine
        #expect(abs(buffer[clickPos]) < 0.5, "Click should be repaired to reasonable level")
    }

    @Test("Ignores natural transients below threshold")
    func ignoresNaturalTransients() {
        // A clean sine wave should trigger no clicks
        var buffer = TestSignalGenerator.sine(
            frequency: 440,
            duration: 0.1,
            sampleRate: 48000,
            amplitude: 0.5
        )

        let config = DeclickConfig(enabled: true, threshold: 8.0, rmsWindowSize: 128, maxClickWidth: 8)
        let result = DeclickProcessor.process(buffer: &buffer, config: config)

        #expect(result.clicksDetected == 0)
    }

    @Test("Respects maxClickWidth — ignores wide alternating regions")
    func respectsMaxWidth() {
        var buffer = TestSignalGenerator.sine(
            frequency: 440,
            duration: 0.1,
            sampleRate: 48000,
            amplitude: 0.1
        )

        // Insert an alternating spike pattern wider than maxClickWidth.
        // Each sample alternates high/low so derivatives remain large
        // throughout the region, producing a single wide flagged group.
        let clickPos = buffer.count / 2
        for i in 0..<20 {
            if clickPos + i < buffer.count {
                buffer[clickPos + i] = (i % 2 == 0) ? 1.0 : -1.0
            }
        }

        let config = DeclickConfig(enabled: true, threshold: 8.0, rmsWindowSize: 128, maxClickWidth: 8)
        _ = DeclickProcessor.process(buffer: &buffer, config: config)

        // The wide alternating region should be detected but NOT repaired
        // because it's wider than maxClickWidth. Some clicks may form at
        // the edges; verify the interior retains its extreme values.
        let spikeRegion = buffer[(clickPos + 2)..<min(clickPos + 18, buffer.count)]
        let maxInRegion = spikeRegion.map(abs).max() ?? 0
        #expect(maxInRegion > 0.5, "Wide disturbance should not be fully repaired")
    }

    @Test("Handles empty buffer")
    func emptyBuffer() {
        var buffer: [Float] = []
        let config = DeclickConfig()
        let result = DeclickProcessor.process(buffer: &buffer, config: config)
        #expect(result.clicksDetected == 0)
        #expect(result.clicksRepaired == 0)
    }

    @Test("Multiple clicks detected independently")
    func multipleClicks() {
        var buffer = TestSignalGenerator.sine(
            frequency: 440,
            duration: 0.2,
            sampleRate: 48000,
            amplitude: 0.1
        )

        // Insert 3 separate clicks
        let positions = [1000, 4000, 7000]
        for pos in positions {
            TestSignalGenerator.insertClick(into: &buffer, at: pos, amplitude: 1.0, width: 1)
        }

        let config = DeclickConfig(enabled: true, threshold: 8.0, rmsWindowSize: 128, maxClickWidth: 8)
        let result = DeclickProcessor.process(buffer: &buffer, config: config)

        #expect(result.clicksDetected >= 3)
        #expect(result.clicksRepaired >= 3)
    }
}
