import Foundation

/// Result of a polish operation.
///
/// Contains the processed audio buffer and diagnostic information
/// about what processing was applied.
public struct PolishResult: Sendable {
    /// Processed PCM audio samples.
    public let buffer: [Float]

    /// Sample rate of the output buffer.
    public let sampleRate: Int

    /// Diagnostic information from each processing stage.
    public let diagnostics: PolishDiagnostics

    public init(buffer: [Float], sampleRate: Int, diagnostics: PolishDiagnostics) {
        self.buffer = buffer
        self.sampleRate = sampleRate
        self.diagnostics = diagnostics
    }
}

/// Diagnostic information from the polish pass.
///
/// Reports measurements and actions taken by each stage,
/// useful for quality monitoring in the Director Review panel.
public struct PolishDiagnostics: Sendable {
    /// Peak amplitude of the input, in dBFS.
    public let inputPeakDB: Float

    /// Peak amplitude of the output, in dBFS.
    public let outputPeakDB: Float

    /// Integrated loudness of the input, in LUFS.
    public let inputLUFS: Float

    /// Integrated loudness of the output, in LUFS.
    public let outputLUFS: Float

    /// Duration trimmed from the end by trailing trim stage, in seconds.
    public let trailingTrimSeconds: Double

    /// Number of clicks detected by the de-click stage.
    public let clicksDetected: Int

    /// Number of clicks successfully repaired.
    public let clicksRepaired: Int

    /// Total gain applied by the loudness normalizer, in dB.
    public let gainAppliedDB: Float

    /// Whether the soft limiter engaged (peak exceeded ceiling).
    public let limiterEngaged: Bool

    /// Total processing time in milliseconds.
    public let processingTimeMs: Double

    public init(
        inputPeakDB: Float,
        outputPeakDB: Float,
        inputLUFS: Float,
        outputLUFS: Float,
        trailingTrimSeconds: Double = 0,
        clicksDetected: Int,
        clicksRepaired: Int,
        gainAppliedDB: Float,
        limiterEngaged: Bool,
        processingTimeMs: Double
    ) {
        self.inputPeakDB = inputPeakDB
        self.outputPeakDB = outputPeakDB
        self.inputLUFS = inputLUFS
        self.outputLUFS = outputLUFS
        self.trailingTrimSeconds = trailingTrimSeconds
        self.clicksDetected = clicksDetected
        self.clicksRepaired = clicksRepaired
        self.gainAppliedDB = gainAppliedDB
        self.limiterEngaged = limiterEngaged
        self.processingTimeMs = processingTimeMs
    }

    /// Empty diagnostics for passthrough or error cases.
    public static let empty = PolishDiagnostics(
        inputPeakDB: -.infinity,
        outputPeakDB: -.infinity,
        inputLUFS: -.infinity,
        outputLUFS: -.infinity,
        trailingTrimSeconds: 0,
        clicksDetected: 0,
        clicksRepaired: 0,
        gainAppliedDB: 0,
        limiterEngaged: false,
        processingTimeMs: 0
    )
}
