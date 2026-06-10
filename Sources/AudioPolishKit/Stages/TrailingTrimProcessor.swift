import Foundation
import Accelerate

/// Trailing silence/noise trim processor.
///
/// Removes near-silent content from the end of audio buffers. Particularly
/// useful for TTS output where the vocoder can produce faint tonal artifacts
/// (hum, buzz) after the speech content ends.
///
/// Algorithm:
/// 1. Walk backward from the end of the buffer
/// 2. Compute windowed RMS at each position
/// 3. Find the last position where RMS exceeds the threshold
/// 4. Trim to that position + fade-out duration
/// 5. Apply a short fade-out to prevent clicks
public enum TrailingTrimProcessor {

    /// Result of trailing trim processing.
    public struct Result {
        /// Number of samples trimmed from the end.
        public let samplesTrimmed: Int

        /// Duration trimmed in seconds.
        public let durationTrimmed: Double

        /// Whether any trimming was performed.
        public var didTrim: Bool { samplesTrimmed > 0 }
    }

    /// Process the buffer in-place, trimming trailing silence/noise.
    ///
    /// - Parameters:
    ///   - buffer: Audio samples (modified in-place, may be shortened)
    ///   - sampleRate: Sample rate in Hz
    ///   - config: Trim configuration
    /// - Returns: Trim result with statistics
    @discardableResult
    public static func process(
        buffer: inout [Float],
        sampleRate: Int,
        config: TrailingTrimConfig
    ) -> Result {
        guard config.enabled, !buffer.isEmpty else {
            return Result(samplesTrimmed: 0, durationTrimmed: 0)
        }

        let windowSamples = max(1, Int(Float(sampleRate) * config.windowMs / 1000.0))
        let fadeOutSamples = max(1, Int(Float(sampleRate) * config.fadeOutMs / 1000.0))
        let minPreserveSamples = Int(Float(sampleRate) * config.minPreserveSeconds)

        // Don't trim if buffer is too short
        guard buffer.count > minPreserveSamples + windowSamples else {
            return Result(samplesTrimmed: 0, durationTrimmed: 0)
        }

        // Find the last sample position where RMS exceeds threshold
        // Walk backward from the end for efficiency
        var lastActivePosition = buffer.count

        // Start from the end minus one window
        var position = buffer.count - windowSamples

        while position >= minPreserveSamples {
            // Compute RMS for window starting at position
            let windowEnd = min(position + windowSamples, buffer.count)
            let windowLength = windowEnd - position

            var rms: Float = 0
            buffer.withUnsafeBufferPointer { ptr in
                let windowPtr = ptr.baseAddress! + position
                vDSP_rmsqv(windowPtr, 1, &rms, vDSP_Length(windowLength))
            }

            if rms > config.rmsThreshold {
                // Found active audio — set trim point after this window
                lastActivePosition = windowEnd
                break
            }

            // Step backward by half a window for overlap
            position -= windowSamples / 2
        }

        // If we walked all the way back, preserve minimum
        if position < minPreserveSamples {
            lastActivePosition = max(lastActivePosition, minPreserveSamples)
        }

        // Add fade-out region
        let trimPoint = min(lastActivePosition + fadeOutSamples, buffer.count)

        // Calculate how many samples to trim
        let samplesTrimmed = buffer.count - trimPoint

        guard samplesTrimmed > 0 else {
            return Result(samplesTrimmed: 0, durationTrimmed: 0)
        }

        // Apply fade-out before truncating
        if fadeOutSamples > 0 && lastActivePosition < buffer.count {
            let fadeStart = lastActivePosition
            let fadeEnd = min(lastActivePosition + fadeOutSamples, buffer.count)
            let fadeLength = fadeEnd - fadeStart

            for i in 0..<fadeLength {
                let t = Float(i) / Float(fadeLength)
                // Cosine fade for smooth rolloff
                let gain = 0.5 * (1.0 + cos(Float.pi * t))
                buffer[fadeStart + i] *= gain
            }
        }

        // Truncate buffer
        buffer.removeLast(samplesTrimmed)

        let durationTrimmed = Double(samplesTrimmed) / Double(sampleRate)

        return Result(samplesTrimmed: samplesTrimmed, durationTrimmed: durationTrimmed)
    }

    /// Analyze trailing region without modifying the buffer.
    ///
    /// - Parameters:
    ///   - buffer: Audio samples to analyze
    ///   - sampleRate: Sample rate in Hz
    ///   - config: Trim configuration
    /// - Returns: Number of samples that would be trimmed
    public static func analyze(
        buffer: [Float],
        sampleRate: Int,
        config: TrailingTrimConfig
    ) -> Int {
        var copy = buffer
        let result = process(buffer: &copy, sampleRate: sampleRate, config: config)
        return result.samplesTrimmed
    }
}
