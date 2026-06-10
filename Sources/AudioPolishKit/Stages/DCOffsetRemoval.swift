import Accelerate

/// Stage 1: DC Offset Removal
///
/// Removes the DC component (non-zero mean) from a PCM buffer.
/// Applied per-segment before crossfading to eliminate "step"
/// discontinuities at splice boundaries.
///
/// Uses `vDSP_meanv` + `vDSP_vsadd` for O(N) single-pass processing.
struct DCOffsetRemoval: Sendable {

    /// Remove DC offset from the buffer in-place.
    ///
    /// - Parameter buffer: PCM samples to process
    /// - Returns: The DC offset that was removed (for diagnostics)
    @discardableResult
    static func process(buffer: inout [Float]) -> Float {
        let count = vDSP_Length(buffer.count)
        guard count > 0 else { return 0 }

        // Compute mean
        var mean: Float = 0
        vDSP_meanv(buffer, 1, &mean, count)

        // Subtract mean
        var negativeMean = -mean
        vDSP_vsadd(buffer, 1, &negativeMean, &buffer, 1, count)

        return mean
    }
}
