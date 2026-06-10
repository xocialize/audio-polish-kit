import Accelerate

/// ITU-R BS.1770-4 integrated loudness measurement.
///
/// Computes integrated loudness in LUFS (Loudness Units Full Scale)
/// using K-weighted filtering with absolute and relative gating.
///
/// ## Algorithm
///
/// 1. Apply K-weighting filter (high-shelf + high-pass)
/// 2. Divide into 400ms blocks with 75% overlap (100ms hop)
/// 3. Compute mean square per block
/// 4. Absolute gate: discard blocks below -70 LUFS
/// 5. Compute ungated loudness from remaining blocks
/// 6. Relative gate: discard blocks below (ungated - 10) LUFS
/// 7. Compute integrated loudness from remaining blocks
struct LUFSMeter: Sendable {

    /// Measure integrated loudness of a mono buffer.
    ///
    /// - Parameters:
    ///   - buffer: PCM audio samples
    ///   - sampleRate: Sample rate in Hz
    /// - Returns: Integrated loudness in LUFS
    static func measureLUFS(buffer: [Float], sampleRate: Int) -> Float {
        let count = buffer.count
        guard count > 0 else { return -.infinity }

        // Apply K-weighting
        let kFilter = KWeightingFilter(sampleRate: sampleRate)
        let weighted = kFilter.apply(to: buffer)

        // Block size: 400ms, hop: 100ms (75% overlap)
        let blockSize = Int(0.4 * Double(sampleRate))
        let hopSize = Int(0.1 * Double(sampleRate))

        guard blockSize > 0, hopSize > 0, count >= blockSize else {
            // Buffer shorter than one block — compute loudness of entire buffer
            return loudnessOfBlock(weighted)
        }

        // Compute mean square per block
        var blockLoudnesses: [Float] = []
        var offset = 0

        while offset + blockSize <= count {
            let block = Array(weighted[offset..<(offset + blockSize)])
            let blockLUFS = loudnessOfBlock(block)
            blockLoudnesses.append(blockLUFS)
            offset += hopSize
        }

        guard !blockLoudnesses.isEmpty else { return -.infinity }

        // Absolute gate: -70 LUFS
        let absoluteGate: Float = -70.0
        let afterAbsoluteGate = blockLoudnesses.filter { $0 > absoluteGate }

        guard !afterAbsoluteGate.isEmpty else { return -.infinity }

        // Compute ungated loudness (mean of linear powers)
        let ungatedLoudness = meanLoudness(afterAbsoluteGate)

        // Relative gate: ungated - 10 LUFS
        let relativeGate = ungatedLoudness - 10.0
        let afterRelativeGate = afterAbsoluteGate.filter { $0 > relativeGate }

        guard !afterRelativeGate.isEmpty else { return -.infinity }

        // Integrated loudness
        return meanLoudness(afterRelativeGate)
    }

    /// Compute loudness (LUFS) of a single block.
    private static func loudnessOfBlock(_ block: [Float]) -> Float {
        guard !block.isEmpty else { return -.infinity }

        var meanSquare: Float = 0
        vDSP_measqv(block, 1, &meanSquare, vDSP_Length(block.count))

        guard meanSquare > 0 else { return -.infinity }

        // LUFS = -0.691 + 10 * log10(mean_square)
        return -0.691 + 10.0 * log10(meanSquare)
    }

    /// Compute mean loudness from a set of block LUFS values.
    ///
    /// Converts each LUFS back to linear power, averages, then converts back.
    private static func meanLoudness(_ blockLUFS: [Float]) -> Float {
        guard !blockLUFS.isEmpty else { return -.infinity }

        let linearPowers = blockLUFS.map { pow(10.0, ($0 + 0.691) / 10.0) }
        let meanPower = linearPowers.reduce(0, +) / Float(linearPowers.count)

        guard meanPower > 0 else { return -.infinity }

        return -0.691 + 10.0 * log10(meanPower)
    }
}
