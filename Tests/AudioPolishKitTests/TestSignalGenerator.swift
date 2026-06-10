import Foundation

/// Generates synthetic test signals for audio processing tests.
///
/// All signals are mono Float32 at the specified sample rate.
enum TestSignalGenerator {

    /// Generate a sine wave.
    ///
    /// - Parameters:
    ///   - frequency: Frequency in Hz
    ///   - duration: Duration in seconds
    ///   - sampleRate: Sample rate in Hz
    ///   - amplitude: Peak amplitude (0.0 to 1.0)
    ///   - dcOffset: DC offset to add
    /// - Returns: PCM samples
    static func sine(
        frequency: Float,
        duration: Double,
        sampleRate: Int,
        amplitude: Float = 0.5,
        dcOffset: Float = 0
    ) -> [Float] {
        let count = Int(duration * Double(sampleRate))
        return (0..<count).map { i in
            let phase = 2.0 * Float.pi * frequency * Float(i) / Float(sampleRate)
            return amplitude * sin(phase) + dcOffset
        }
    }

    /// Generate a DC signal (constant value).
    static func dc(value: Float, duration: Double, sampleRate: Int) -> [Float] {
        let count = Int(duration * Double(sampleRate))
        return [Float](repeating: value, count: count)
    }

    /// Generate silence.
    static func silence(duration: Double, sampleRate: Int) -> [Float] {
        let count = Int(duration * Double(sampleRate))
        return [Float](repeating: 0, count: count)
    }

    /// Generate pink noise (approximate, using filtered white noise).
    static func pinkNoise(
        duration: Double,
        sampleRate: Int,
        amplitude: Float = 0.1,
        seed: UInt64 = 42
    ) -> [Float] {
        let count = Int(duration * Double(sampleRate))
        var rng = SeededRNG(seed: seed)

        // Simple pink noise approximation using Paul Kellet's method
        var b0: Float = 0, b1: Float = 0, b2: Float = 0
        var b3: Float = 0, b4: Float = 0, b5: Float = 0, b6: Float = 0

        return (0..<count).map { _ in
            let white = Float.random(in: -1...1, using: &rng)
            b0 = 0.99886 * b0 + white * 0.0555179
            b1 = 0.99332 * b1 + white * 0.0750759
            b2 = 0.96900 * b2 + white * 0.1538520
            b3 = 0.86650 * b3 + white * 0.3104856
            b4 = 0.55000 * b4 + white * 0.5329522
            b5 = -0.7616 * b5 - white * 0.0168980
            let pink = b0 + b1 + b2 + b3 + b4 + b5 + b6 + white * 0.5362
            b6 = white * 0.115926
            return pink * amplitude * 0.11  // Scale to approximate amplitude
        }
    }

    /// Insert a click (spike) into a buffer at the given position.
    ///
    /// - Parameters:
    ///   - buffer: Buffer to modify
    ///   - position: Sample index for the click
    ///   - amplitude: Click amplitude (should be much higher than signal)
    ///   - width: Click width in samples (1 = single sample spike)
    static func insertClick(
        into buffer: inout [Float],
        at position: Int,
        amplitude: Float = 1.0,
        width: Int = 1
    ) {
        for i in 0..<width {
            let idx = position + i
            if idx < buffer.count {
                buffer[idx] = amplitude
            }
        }
    }

    /// Create a buffer by concatenating two sine waves at different phases
    /// (simulates a splice point discontinuity).
    static func splicedSines(
        frequency: Float,
        duration: Double,
        sampleRate: Int,
        splicePoint: Int? = nil,
        phaseJump: Float = Float.pi * 0.7
    ) -> (buffer: [Float], splicePoint: Int) {
        let count = Int(duration * Double(sampleRate))
        let splice = splicePoint ?? count / 2
        let amplitude: Float = 0.5

        var buffer = [Float](repeating: 0, count: count)

        // First segment: sine at phase 0
        for i in 0..<splice {
            let phase = 2.0 * Float.pi * frequency * Float(i) / Float(sampleRate)
            buffer[i] = amplitude * sin(phase)
        }

        // Second segment: sine at phase + phaseJump (creates discontinuity)
        for i in splice..<count {
            let phase = 2.0 * Float.pi * frequency * Float(i) / Float(sampleRate) + phaseJump
            buffer[i] = amplitude * sin(phase)
        }

        return (buffer, splice)
    }
}

/// Deterministic random number generator for reproducible test signals.
struct SeededRNG: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        // xorshift64
        state ^= state << 13
        state ^= state >> 7
        state ^= state << 17
        return state
    }
}
