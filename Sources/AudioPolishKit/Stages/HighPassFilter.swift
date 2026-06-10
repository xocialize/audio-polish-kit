import Accelerate

/// Stage 5: High-Pass Filter (Subsonic Removal)
///
/// Removes subsonic rumble, DC drift from cumulative floating-point errors,
/// and low-frequency artifacts from sample rate conversion.
///
/// Implemented as a Butterworth high-pass biquad IIR filter via `vDSP_biquad`.
struct HighPassFilter: Sendable {

    /// Apply high-pass filtering to the buffer in-place.
    ///
    /// - Parameters:
    ///   - buffer: PCM samples to process
    ///   - sampleRate: Sample rate in Hz
    ///   - config: High-pass filter configuration
    static func process(
        buffer: inout [Float],
        sampleRate: Int,
        config: HighPassConfig
    ) {
        guard !buffer.isEmpty else { return }

        let filter: BiquadFilter
        switch config.order {
        case 4:
            filter = BiquadFilter.highPass4thOrder(
                cutoffHz: config.cutoffHz,
                sampleRate: sampleRate
            )
        default:
            // Default: 2nd order (12 dB/octave)
            filter = BiquadFilter.highPass(
                cutoffHz: config.cutoffHz,
                sampleRate: sampleRate
            )
        }

        filter.apply(to: &buffer)
    }
}
