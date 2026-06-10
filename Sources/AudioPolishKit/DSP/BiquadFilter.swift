import Accelerate

/// A biquad IIR filter using direct-form II transposed implementation.
///
/// Wraps manual biquad coefficient computation with factory methods for
/// common filter types (high-pass, high-shelf).
///
/// Each instance maintains filter state (delay elements) so it can be
/// used for streaming / block-by-block processing.
final class BiquadFilter: @unchecked Sendable {

    /// Biquad coefficients per section: [b0, b1, b2, a1, a2]
    private let sections: [[Double]]

    /// Filter delay state per section (2 delay elements each).
    private var delays: [[Double]]

    /// Create a single-section biquad with the given coefficients.
    ///
    /// Coefficients are in the order: `[b0, b1, b2, a1, a2]`.
    /// Note: `a0` is normalized to 1.0.
    init(coefficients: [Double]) {
        precondition(coefficients.count == 5, "Biquad requires exactly 5 coefficients")
        self.sections = [coefficients]
        self.delays = [[0, 0]]
    }

    /// Create a multi-section biquad (cascaded).
    ///
    /// `coefficients` has `sectionCount × 5` elements.
    init(coefficients: [Double], sections sectionCount: Int) {
        precondition(coefficients.count == sectionCount * 5)
        var secs: [[Double]] = []
        for i in 0..<sectionCount {
            let offset = i * 5
            secs.append(Array(coefficients[offset..<offset + 5]))
        }
        self.sections = secs
        self.delays = Array(repeating: [0, 0], count: sectionCount)
    }

    /// Reset filter state (delay elements) to zero.
    func reset() {
        for i in 0..<delays.count {
            delays[i] = [0, 0]
        }
    }

    /// Apply the filter to a buffer in-place.
    ///
    /// Uses Direct Form II Transposed implementation for each biquad section.
    func apply(to buffer: inout [Float]) {
        let count = buffer.count
        guard count > 0 else { return }

        for sectionIndex in 0..<sections.count {
            let c = sections[sectionIndex]
            let b0 = c[0], b1 = c[1], b2 = c[2], a1 = c[3], a2 = c[4]
            var d0 = delays[sectionIndex][0]
            var d1 = delays[sectionIndex][1]

            for i in 0..<count {
                let x = Double(buffer[i])
                let y = b0 * x + d0
                d0 = b1 * x - a1 * y + d1
                d1 = b2 * x - a2 * y
                buffer[i] = Float(y)
            }

            delays[sectionIndex][0] = d0
            delays[sectionIndex][1] = d1
        }
    }

    /// Apply the filter to a buffer, returning a new buffer.
    func process(_ input: [Float]) -> [Float] {
        var output = input
        apply(to: &output)
        return output
    }

    // MARK: - Factory Methods

    /// Create a second-order Butterworth high-pass filter.
    ///
    /// - Parameters:
    ///   - cutoffHz: Cutoff frequency in Hz
    ///   - sampleRate: Sample rate in Hz
    /// - Returns: Configured biquad filter
    static func highPass(cutoffHz: Float, sampleRate: Int) -> BiquadFilter {
        let omega = 2.0 * Double.pi * Double(cutoffHz) / Double(sampleRate)
        let cosOmega = cos(omega)
        let sinOmega = sin(omega)
        let alpha = sinOmega / (2.0 * sqrt(2.0)) // Q = sqrt(2)/2 for Butterworth

        let a0 = 1.0 + alpha
        let b0 = ((1.0 + cosOmega) / 2.0) / a0
        let b1 = (-(1.0 + cosOmega)) / a0
        let b2 = ((1.0 + cosOmega) / 2.0) / a0
        let a1 = (-2.0 * cosOmega) / a0
        let a2 = (1.0 - alpha) / a0

        return BiquadFilter(coefficients: [b0, b1, b2, a1, a2])
    }

    /// Create a fourth-order Butterworth high-pass filter (two cascaded sections).
    ///
    /// - Parameters:
    ///   - cutoffHz: Cutoff frequency in Hz
    ///   - sampleRate: Sample rate in Hz
    /// - Returns: Configured biquad filter with 2 sections
    static func highPass4thOrder(cutoffHz: Float, sampleRate: Int) -> BiquadFilter {
        // Fourth-order Butterworth = two cascaded 2nd-order sections
        // with Q values: Q1 = 0.5412, Q2 = 1.3066
        let qValues = [0.5412, 1.3066]
        var allCoeffs: [Double] = []

        for q in qValues {
            let omega = 2.0 * Double.pi * Double(cutoffHz) / Double(sampleRate)
            let cosOmega = cos(omega)
            let sinOmega = sin(omega)
            let alpha = sinOmega / (2.0 * q)

            let a0 = 1.0 + alpha
            let b0 = ((1.0 + cosOmega) / 2.0) / a0
            let b1 = (-(1.0 + cosOmega)) / a0
            let b2 = ((1.0 + cosOmega) / 2.0) / a0
            let a1 = (-2.0 * cosOmega) / a0
            let a2 = (1.0 - alpha) / a0

            allCoeffs.append(contentsOf: [b0, b1, b2, a1, a2])
        }

        return BiquadFilter(coefficients: allCoeffs, sections: 2)
    }

    /// Create a high-shelf filter.
    ///
    /// Used for K-weighting pre-filter (ITU-R BS.1770).
    ///
    /// - Parameters:
    ///   - gainDB: Shelf gain in dB
    ///   - frequency: Center frequency in Hz
    ///   - sampleRate: Sample rate in Hz
    ///   - q: Q factor (default: 0.7071 = Butterworth)
    /// - Returns: Configured biquad filter
    static func highShelf(gainDB: Float, frequency: Float, sampleRate: Int, q: Float = 0.7071) -> BiquadFilter {
        let a = pow(10.0, Double(gainDB) / 40.0)
        let omega = 2.0 * Double.pi * Double(frequency) / Double(sampleRate)
        let cosOmega = cos(omega)
        let sinOmega = sin(omega)
        let alpha = sinOmega / (2.0 * Double(q))
        let sqrtA = sqrt(a)

        let a0 = (a + 1.0) - (a - 1.0) * cosOmega + 2.0 * sqrtA * alpha
        let b0 = (a * ((a + 1.0) + (a - 1.0) * cosOmega + 2.0 * sqrtA * alpha)) / a0
        let b1 = (-2.0 * a * ((a - 1.0) + (a + 1.0) * cosOmega)) / a0
        let b2 = (a * ((a + 1.0) + (a - 1.0) * cosOmega - 2.0 * sqrtA * alpha)) / a0
        let a1 = (2.0 * ((a - 1.0) - (a + 1.0) * cosOmega)) / a0
        let a2 = ((a + 1.0) - (a - 1.0) * cosOmega - 2.0 * sqrtA * alpha) / a0

        return BiquadFilter(coefficients: [b0, b1, b2, a1, a2])
    }
}
