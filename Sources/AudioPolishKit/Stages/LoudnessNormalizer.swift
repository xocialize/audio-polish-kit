import Accelerate

/// Stage 4: Loudness Normalization (EBU R128)
///
/// Measures integrated loudness using ITU-R BS.1770-4 and applies
/// gain to reach the target LUFS level. Gain is clamped to `maxGainDB`
/// to prevent extreme boosting of near-silent segments.
struct LoudnessNormalizer: Sendable {

    /// Result of loudness normalization.
    struct Result: Sendable {
        /// Input loudness in LUFS.
        let inputLUFS: Float
        /// Output loudness in LUFS.
        let outputLUFS: Float
        /// Gain applied in dB.
        let gainAppliedDB: Float
    }

    /// Normalize loudness of the buffer in-place.
    ///
    /// - Parameters:
    ///   - buffer: PCM samples to process
    ///   - sampleRate: Sample rate in Hz
    ///   - config: Loudness normalization configuration
    /// - Returns: Measurement results
    @discardableResult
    static func process(
        buffer: inout [Float],
        sampleRate: Int,
        config: LoudnessConfig
    ) -> Result {
        let count = buffer.count
        guard count > 0 else {
            return Result(inputLUFS: -.infinity, outputLUFS: -.infinity, gainAppliedDB: 0)
        }

        // Measure input loudness
        let inputLUFS = LUFSMeter.measureLUFS(buffer: buffer, sampleRate: sampleRate)

        guard inputLUFS.isFinite else {
            return Result(inputLUFS: inputLUFS, outputLUFS: inputLUFS, gainAppliedDB: 0)
        }

        // Compute required gain
        var gainDB = config.targetLUFS - inputLUFS

        // Clamp gain
        gainDB = min(gainDB, config.maxGainDB)
        gainDB = max(gainDB, -config.maxGainDB)

        // Convert to linear gain
        var gain = pow(10.0, gainDB / 20.0)

        // Apply gain via vDSP
        vDSP_vsmul(buffer, 1, &gain, &buffer, 1, vDSP_Length(count))

        // Measure output loudness
        let outputLUFS = LUFSMeter.measureLUFS(buffer: buffer, sampleRate: sampleRate)

        return Result(inputLUFS: inputLUFS, outputLUFS: outputLUFS, gainAppliedDB: gainDB)
    }
}
