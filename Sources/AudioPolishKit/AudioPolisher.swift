import Foundation
import Accelerate

/// Headless audio polishing engine.
///
/// Processes PCM audio through a configurable 7-stage chain:
/// 1. DC Offset Removal
/// 2. Trailing Silence/Noise Trim
/// 3. De-click (Transient Pop Removal)
/// 4. Crossfade at Splice Points
/// 5. Loudness Normalization (EBU R128)
/// 6. High-Pass Filter (Subsonic Removal)
/// 7. Soft Limiter (Peak Protection)
///
/// All processing is deterministic and O(N). Thread-safe for concurrent use
/// (config updates are synchronized).
///
/// ## Usage
///
/// ```swift
/// let polisher = AudioPolisher(config: .broadcast)
/// let result = polisher.polish(buffer: samples, sampleRate: 48000)
/// // result.buffer contains processed audio
/// // result.diagnostics contains measurements
/// ```
public final class AudioPolisher: @unchecked Sendable {

    private var config: PolishConfig
    private let lock = NSLock()

    /// Create a polisher with the given configuration.
    ///
    /// - Parameter config: Processing chain configuration. Default: `.broadcast`
    public init(config: PolishConfig = .broadcast) {
        self.config = config
    }

    /// Update the configuration (thread-safe).
    public func updateConfig(_ newConfig: PolishConfig) {
        lock.lock()
        defer { lock.unlock() }
        config = newConfig
    }

    /// Get a thread-safe copy of the current config.
    private func currentConfig() -> PolishConfig {
        lock.lock()
        defer { lock.unlock() }
        return config
    }

    // MARK: - Polish Methods

    /// Polish a single contiguous buffer (no splice points).
    ///
    /// Applies all enabled stages except crossfade (no splice points provided).
    ///
    /// - Parameters:
    ///   - buffer: PCM audio samples
    ///   - sampleRate: Sample rate in Hz
    /// - Returns: Processed audio with diagnostics
    public func polish(buffer: [Float], sampleRate: Int) -> PolishResult {
        return polish(buffer: buffer, sampleRate: sampleRate, splicePoints: [])
    }

    /// Polish an assembled buffer with known splice points.
    ///
    /// Applies all enabled stages including crossfade at splice points.
    ///
    /// - Parameters:
    ///   - buffer: PCM audio samples
    ///   - sampleRate: Sample rate in Hz
    ///   - splicePoints: Sample indices where segments were joined
    /// - Returns: Processed audio with diagnostics
    public func polish(
        buffer: [Float],
        sampleRate: Int,
        splicePoints: [Int]
    ) -> PolishResult {
        let startTime = CFAbsoluteTimeGetCurrent()
        let cfg = currentConfig()

        guard !buffer.isEmpty else {
            return PolishResult(buffer: buffer, sampleRate: sampleRate, diagnostics: .empty)
        }

        var output = buffer

        // Measure input
        let inputPeakDB = peakDB(of: output)
        let inputLUFS = LUFSMeter.measureLUFS(buffer: output, sampleRate: sampleRate)

        // Stage 1: DC Offset Removal
        if cfg.dcOffset.enabled {
            DCOffsetRemoval.process(buffer: &output)
        }

        // Stage 2: Trailing Silence/Noise Trim
        var trimResult = TrailingTrimProcessor.Result(samplesTrimmed: 0, durationTrimmed: 0)
        if cfg.trailingTrim.enabled {
            trimResult = TrailingTrimProcessor.process(
                buffer: &output,
                sampleRate: sampleRate,
                config: cfg.trailingTrim
            )
        }

        // Stage 3: De-click
        var clickResult = DeclickProcessor.Result(clicksDetected: 0, clicksRepaired: 0)
        if cfg.declick.enabled {
            clickResult = DeclickProcessor.process(buffer: &output, config: cfg.declick)
        }

        // Stage 4: Crossfade
        if cfg.crossfade.enabled && !splicePoints.isEmpty {
            CrossfadeProcessor.process(
                buffer: &output,
                splicePoints: splicePoints,
                sampleRate: sampleRate,
                config: cfg.crossfade
            )
        }

        // Stage 5: Loudness Normalization
        var loudnessResult = LoudnessNormalizer.Result(
            inputLUFS: inputLUFS, outputLUFS: inputLUFS, gainAppliedDB: 0
        )
        if cfg.loudness.enabled {
            loudnessResult = LoudnessNormalizer.process(
                buffer: &output,
                sampleRate: sampleRate,
                config: cfg.loudness
            )
        }

        // Stage 6: High-Pass Filter
        if cfg.highPass.enabled {
            HighPassFilter.process(buffer: &output, sampleRate: sampleRate, config: cfg.highPass)
        }

        // Stage 7: Soft Limiter
        var limiterResult = SoftLimiter.Result(engaged: false, inputPeakDB: 0, outputPeakDB: 0)
        if cfg.limiter.enabled {
            limiterResult = SoftLimiter.process(buffer: &output, config: cfg.limiter)
        }

        // Measure output
        let outputPeakDB = peakDB(of: output)
        let outputLUFS = cfg.loudness.enabled
            ? loudnessResult.outputLUFS
            : LUFSMeter.measureLUFS(buffer: output, sampleRate: sampleRate)

        let elapsed = (CFAbsoluteTimeGetCurrent() - startTime) * 1000.0

        let diagnostics = PolishDiagnostics(
            inputPeakDB: inputPeakDB,
            outputPeakDB: outputPeakDB,
            inputLUFS: inputLUFS,
            outputLUFS: outputLUFS,
            trailingTrimSeconds: trimResult.durationTrimmed,
            clicksDetected: clickResult.clicksDetected,
            clicksRepaired: clickResult.clicksRepaired,
            gainAppliedDB: loudnessResult.gainAppliedDB,
            limiterEngaged: limiterResult.engaged,
            processingTimeMs: elapsed
        )

        return PolishResult(buffer: output, sampleRate: sampleRate, diagnostics: diagnostics)
    }

    /// Polish a list of segments, assembling with crossfades.
    ///
    /// Applies per-segment DC offset removal and de-clicking, then
    /// assembles with crossfades, then applies whole-track normalization
    /// and limiting.
    ///
    /// - Parameters:
    ///   - segments: Audio segments with timing metadata
    ///   - sampleRate: Target sample rate
    /// - Returns: Assembled and processed audio with diagnostics
    public func polishAndAssemble(
        segments: [AudioSegment],
        sampleRate: Int
    ) -> PolishResult {
        let startTime = CFAbsoluteTimeGetCurrent()
        let cfg = currentConfig()

        guard !segments.isEmpty else {
            return PolishResult(buffer: [], sampleRate: sampleRate, diagnostics: .empty)
        }

        // Per-segment processing: DC offset + de-click
        var processedSegments: [AudioSegment] = []
        var totalClicks = 0
        var totalRepairs = 0

        for segment in segments {
            var samples = segment.samples

            if cfg.dcOffset.enabled {
                DCOffsetRemoval.process(buffer: &samples)
            }

            if cfg.declick.enabled {
                let result = DeclickProcessor.process(buffer: &samples, config: cfg.declick)
                totalClicks += result.clicksDetected
                totalRepairs += result.clicksRepaired
            }

            processedSegments.append(AudioSegment(
                samples: samples,
                startTime: segment.startTime,
                originalDuration: segment.originalDuration,
                metadata: segment.metadata
            ))
        }

        // Assemble with crossfades
        let (assembled, _) = CrossfadeProcessor.assembleWithCrossfades(
            segments: processedSegments,
            sampleRate: sampleRate,
            config: cfg.crossfade
        )

        guard !assembled.isEmpty else {
            return PolishResult(buffer: [], sampleRate: sampleRate, diagnostics: .empty)
        }

        var output = assembled

        // Trailing trim (on assembled output before loudness normalization)
        var trimResult = TrailingTrimProcessor.Result(samplesTrimmed: 0, durationTrimmed: 0)
        if cfg.trailingTrim.enabled {
            trimResult = TrailingTrimProcessor.process(
                buffer: &output,
                sampleRate: sampleRate,
                config: cfg.trailingTrim
            )
        }

        // Measure input (post-assembly, post-trim)
        let inputPeakDB = peakDB(of: output)
        let inputLUFS = LUFSMeter.measureLUFS(buffer: output, sampleRate: sampleRate)

        // Whole-track loudness normalization
        var loudnessResult = LoudnessNormalizer.Result(
            inputLUFS: inputLUFS, outputLUFS: inputLUFS, gainAppliedDB: 0
        )
        if cfg.loudness.enabled {
            loudnessResult = LoudnessNormalizer.process(
                buffer: &output,
                sampleRate: sampleRate,
                config: cfg.loudness
            )
        }

        // High-pass filter
        if cfg.highPass.enabled {
            HighPassFilter.process(buffer: &output, sampleRate: sampleRate, config: cfg.highPass)
        }

        // Soft limiter
        var limiterResult = SoftLimiter.Result(engaged: false, inputPeakDB: 0, outputPeakDB: 0)
        if cfg.limiter.enabled {
            limiterResult = SoftLimiter.process(buffer: &output, config: cfg.limiter)
        }

        let outputPeakDB = peakDB(of: output)
        let outputLUFS = cfg.loudness.enabled
            ? loudnessResult.outputLUFS
            : LUFSMeter.measureLUFS(buffer: output, sampleRate: sampleRate)

        let elapsed = (CFAbsoluteTimeGetCurrent() - startTime) * 1000.0

        let diagnostics = PolishDiagnostics(
            inputPeakDB: inputPeakDB,
            outputPeakDB: outputPeakDB,
            inputLUFS: inputLUFS,
            outputLUFS: outputLUFS,
            trailingTrimSeconds: trimResult.durationTrimmed,
            clicksDetected: totalClicks,
            clicksRepaired: totalRepairs,
            gainAppliedDB: loudnessResult.gainAppliedDB,
            limiterEngaged: limiterResult.engaged,
            processingTimeMs: elapsed
        )

        return PolishResult(buffer: output, sampleRate: sampleRate, diagnostics: diagnostics)
    }

    /// Measure loudness without processing (for preview/analysis).
    ///
    /// - Parameters:
    ///   - buffer: PCM audio samples
    ///   - sampleRate: Sample rate in Hz
    /// - Returns: Diagnostics with input measurements only
    public func measure(buffer: [Float], sampleRate: Int) -> PolishDiagnostics {
        let startTime = CFAbsoluteTimeGetCurrent()

        let peak = peakDB(of: buffer)
        let lufs = LUFSMeter.measureLUFS(buffer: buffer, sampleRate: sampleRate)

        let elapsed = (CFAbsoluteTimeGetCurrent() - startTime) * 1000.0

        return PolishDiagnostics(
            inputPeakDB: peak,
            outputPeakDB: peak,
            inputLUFS: lufs,
            outputLUFS: lufs,
            clicksDetected: 0,
            clicksRepaired: 0,
            gainAppliedDB: 0,
            limiterEngaged: false,
            processingTimeMs: elapsed
        )
    }

    // MARK: - File Convenience

    /// Polish audio from a file URL, write result to output URL.
    ///
    /// - Parameters:
    ///   - input: Input audio file URL
    ///   - output: Output WAV file URL
    ///   - config: Optional config override for this operation
    /// - Returns: Processing diagnostics
    @discardableResult
    public func polishFile(
        input: URL,
        output: URL,
        config: PolishConfig? = nil
    ) throws -> PolishDiagnostics {
        // Temporarily apply config override if provided
        if let override = config {
            updateConfig(override)
        }

        let (samples, sampleRate) = try WAVReader.read(from: input)
        let result = polish(buffer: samples, sampleRate: sampleRate)
        try WAVWriter.write(samples: result.buffer, sampleRate: result.sampleRate, to: output)

        return result.diagnostics
    }

    /// Polish all audio files in a directory (batch mode).
    ///
    /// - Parameters:
    ///   - input: Input directory URL
    ///   - output: Output directory URL
    ///   - config: Optional config override
    ///   - progress: Progress callback (0.0 to 1.0)
    /// - Returns: Dictionary of filename → diagnostics
    public func polishDirectory(
        input: URL,
        output: URL,
        config: PolishConfig? = nil,
        progress: ((Float) -> Void)? = nil
    ) throws -> [String: PolishDiagnostics] {
        if let override = config {
            updateConfig(override)
        }

        // Create output directory if needed
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

        // Find audio files
        let fileManager = FileManager.default
        let contents = try fileManager.contentsOfDirectory(at: input, includingPropertiesForKeys: nil)
        let audioExtensions = Set(["wav", "aif", "aiff", "caf", "m4a"])
        let audioFiles = contents.filter { audioExtensions.contains($0.pathExtension.lowercased()) }

        var results: [String: PolishDiagnostics] = [:]

        for (index, file) in audioFiles.enumerated() {
            let outputFile = output.appendingPathComponent(file.lastPathComponent)
                .deletingPathExtension()
                .appendingPathExtension("wav")

            let diagnostics = try polishFile(input: file, output: outputFile)
            results[file.lastPathComponent] = diagnostics

            progress?(Float(index + 1) / Float(audioFiles.count))
        }

        return results
    }

    // MARK: - Helpers

    /// Compute peak amplitude in dBFS.
    private func peakDB(of buffer: [Float]) -> Float {
        guard !buffer.isEmpty else { return -.infinity }
        var peak: Float = 0
        vDSP_maxmgv(buffer, 1, &peak, vDSP_Length(buffer.count))
        return peak > 0 ? 20.0 * log10(peak) : -.infinity
    }
}
