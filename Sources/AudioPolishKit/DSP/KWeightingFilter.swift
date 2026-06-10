import Accelerate

/// ITU-R BS.1770-4 K-weighting filter for loudness measurement.
///
/// K-weighting consists of two cascaded filters:
/// 1. **Pre-filter:** High-shelf +4 dB at 1681 Hz (models the acoustic effect of the head)
/// 2. **High-pass:** Second-order high-pass at 38 Hz (removes subsonic content)
///
/// The K-weighted signal is then used for mean-square computation in LUFS measurement.
final class KWeightingFilter: @unchecked Sendable {

    private let preFilter: BiquadFilter   // High-shelf stage
    private let highPass: BiquadFilter    // High-pass stage

    /// Create a K-weighting filter for the given sample rate.
    init(sampleRate: Int) {
        // Stage 1: High-shelf +4 dB at 1681 Hz
        // ITU-R BS.1770 specifies exact coefficients for 48kHz,
        // but we compute them for any sample rate.
        preFilter = BiquadFilter.highShelf(
            gainDB: 4.0,
            frequency: 1681.0,
            sampleRate: sampleRate,
            q: 0.7071
        )

        // Stage 2: High-pass at 38 Hz
        highPass = BiquadFilter.highPass(cutoffHz: 38.0, sampleRate: sampleRate)
    }

    /// Reset filter state for both stages.
    func reset() {
        preFilter.reset()
        highPass.reset()
    }

    /// Apply K-weighting to a buffer, returning the weighted signal.
    ///
    /// The output is used for mean-square computation in LUFS measurement.
    func apply(to buffer: [Float]) -> [Float] {
        var weighted = buffer
        preFilter.apply(to: &weighted)
        highPass.apply(to: &weighted)
        return weighted
    }
}
