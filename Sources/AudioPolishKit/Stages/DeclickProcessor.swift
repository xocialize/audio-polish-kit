import Accelerate

/// Stage 2: De-click (Transient Pop Removal)
///
/// Detects and repairs short transient pops caused by waveform
/// discontinuities, codec artifacts, or sample rate conversion glitches.
///
/// ## Algorithm
///
/// 1. Compute local RMS in a sliding window
/// 2. Compute sample-to-sample absolute derivative
/// 3. Flag samples where derivative exceeds `threshold × local_RMS`
/// 4. For each flagged region (up to `maxClickWidth` consecutive samples):
///    replace with linear interpolation between clean flanking samples
struct DeclickProcessor: Sendable {

    /// Result of de-click processing.
    struct Result: Sendable {
        /// Number of clicks detected.
        let clicksDetected: Int
        /// Number of clicks successfully repaired.
        let clicksRepaired: Int
    }

    /// Process a buffer in-place, detecting and repairing clicks.
    ///
    /// - Parameters:
    ///   - buffer: PCM samples to process
    ///   - config: De-click configuration
    /// - Returns: Detection and repair counts
    @discardableResult
    static func process(buffer: inout [Float], config: DeclickConfig) -> Result {
        let count = buffer.count
        guard count > 2 else { return Result(clicksDetected: 0, clicksRepaired: 0) }

        let windowSize = config.rmsWindowSize
        let threshold = config.threshold
        let maxWidth = config.maxClickWidth

        // Compute sample-to-sample derivative: |sample[i] - sample[i-1]|
        var derivative = [Float](repeating: 0, count: count)
        for i in 1..<count {
            derivative[i] = abs(buffer[i] - buffer[i - 1])
        }

        // Compute local RMS in sliding window
        var localRMS = [Float](repeating: 0, count: count)
        computeLocalRMS(buffer: buffer, output: &localRMS, windowSize: windowSize)

        // Flag samples where derivative exceeds threshold × local_RMS
        var flagged = [Bool](repeating: false, count: count)
        for i in 1..<count {
            let rmsValue = max(localRMS[i], 1e-10)  // Floor to avoid division by zero
            if derivative[i] > threshold * rmsValue {
                flagged[i] = true
            }
        }

        // Group consecutive flagged samples into click regions
        var clicksDetected = 0
        var clicksRepaired = 0
        var i = 1

        while i < count {
            if flagged[i] {
                // Find extent of flagged region
                let start = i
                while i < count && flagged[i] {
                    i += 1
                }
                let end = i  // exclusive
                let width = end - start

                clicksDetected += 1

                if width <= maxWidth {
                    // Repair by linear interpolation
                    let leftSample = buffer[max(start - 1, 0)]
                    let rightSample = buffer[min(end, count - 1)]

                    for j in start..<end {
                        let t = Float(j - start + 1) / Float(width + 1)
                        buffer[j] = leftSample + t * (rightSample - leftSample)
                    }

                    clicksRepaired += 1
                }
                // Wider regions are left untouched (likely intentional transients)
            } else {
                i += 1
            }
        }

        return Result(clicksDetected: clicksDetected, clicksRepaired: clicksRepaired)
    }

    /// Compute local RMS using a sliding window.
    ///
    /// For each sample, computes the RMS of a centered window of `windowSize` samples.
    private static func computeLocalRMS(buffer: [Float], output: inout [Float], windowSize: Int) {
        let count = buffer.count
        let halfWindow = windowSize / 2

        for i in 0..<count {
            let start = max(0, i - halfWindow)
            let end = min(count, i + halfWindow)
            let windowLength = end - start

            guard windowLength > 0 else {
                output[i] = 0
                continue
            }

            // Mean square of the window
            var meanSquare: Float = 0
            let slice = Array(buffer[start..<end])
            vDSP_measqv(slice, 1, &meanSquare, vDSP_Length(windowLength))
            output[i] = sqrt(meanSquare)
        }
    }
}
