import Accelerate

/// Stage 6: Soft Limiter (Peak Protection)
///
/// Prevents digital clipping by applying soft-knee compression
/// above the knee threshold and enforcing a hard ceiling.
///
/// ## Algorithm
///
/// 1. Compute peak amplitude via `vDSP_maxmgv`
/// 2. If peak ≤ ceiling: no processing needed
/// 3. Apply soft-knee gain reduction using `tanh` above knee threshold
/// 4. Enforce hard ceiling via `vDSP_vclip`
struct SoftLimiter: Sendable {

    /// Result of limiter processing.
    struct Result: Sendable {
        /// Whether the limiter engaged (peak exceeded ceiling).
        let engaged: Bool
        /// Peak amplitude before limiting, in dBFS.
        let inputPeakDB: Float
        /// Peak amplitude after limiting, in dBFS.
        let outputPeakDB: Float
    }

    /// Apply soft limiting to the buffer in-place.
    ///
    /// - Parameters:
    ///   - buffer: PCM samples to process
    ///   - config: Limiter configuration
    /// - Returns: Whether the limiter engaged
    @discardableResult
    static func process(buffer: inout [Float], config: LimiterConfig) -> Result {
        let count = vDSP_Length(buffer.count)
        guard count > 0 else {
            return Result(engaged: false, inputPeakDB: -Float.infinity, outputPeakDB: -Float.infinity)
        }

        // Measure input peak
        var inputPeak: Float = 0
        vDSP_maxmgv(buffer, 1, &inputPeak, count)

        let inputPeakDB: Float = inputPeak > 0 ? 20.0 * log10(inputPeak) : -Float.infinity
        let ceilingLinear = pow(10.0, config.ceilingDB / 20.0)
        let kneeLinear = pow(10.0, config.kneeDB / 20.0)

        // Check if limiting is needed
        guard inputPeak > kneeLinear else {
            return Result(engaged: false, inputPeakDB: inputPeakDB, outputPeakDB: inputPeakDB)
        }

        // Apply soft-knee compression using tanh
        let kneeWidth = ceilingLinear - kneeLinear
        guard kneeWidth > 0 else {
            // If knee == ceiling, just hard-clip
            var lo = -ceilingLinear
            var hi = ceilingLinear
            vDSP_vclip(buffer, 1, &lo, &hi, &buffer, 1, count)

            var outputPeak: Float = 0
            vDSP_maxmgv(buffer, 1, &outputPeak, count)
            let outputPeakDB: Float = outputPeak > 0 ? 20.0 * log10(outputPeak) : -Float.infinity
            return Result(engaged: true, inputPeakDB: inputPeakDB, outputPeakDB: outputPeakDB)
        }

        for i in 0..<Int(count) {
            let sample = buffer[i]
            let absSample = abs(sample)

            if absSample > kneeLinear {
                // Soft-knee compression using tanh
                let excess = (absSample - kneeLinear) / kneeWidth
                let compressed = kneeLinear + kneeWidth * tanh(excess)
                buffer[i] = sample > 0 ? compressed : -compressed
            }
        }

        // Hard ceiling clamp
        var lo = -ceilingLinear
        var hi = ceilingLinear
        vDSP_vclip(buffer, 1, &lo, &hi, &buffer, 1, count)

        // Measure output peak
        var outputPeak: Float = 0
        vDSP_maxmgv(buffer, 1, &outputPeak, count)
        let outputPeakDB: Float = outputPeak > 0 ? 20.0 * log10(outputPeak) : -Float.infinity

        return Result(engaged: true, inputPeakDB: inputPeakDB, outputPeakDB: outputPeakDB)
    }
}
