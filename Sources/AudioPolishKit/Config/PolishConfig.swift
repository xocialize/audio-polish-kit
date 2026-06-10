import Foundation

/// Configuration for the entire audio polish chain.
///
/// Each stage has its own sub-configuration with an `enabled` flag.
/// Use the static presets (`.broadcast`, `.streaming`, `.transparent`)
/// for common configurations.
public struct PolishConfig: Codable, Sendable {
    /// DC offset removal configuration.
    public var dcOffset: DCOffsetConfig

    /// Trailing silence/noise trim configuration.
    public var trailingTrim: TrailingTrimConfig

    /// De-click (transient pop removal) configuration.
    public var declick: DeclickConfig

    /// Crossfade configuration for splice points.
    public var crossfade: CrossfadeConfig

    /// Loudness normalization (EBU R128) configuration.
    public var loudness: LoudnessConfig

    /// High-pass filter (subsonic removal) configuration.
    public var highPass: HighPassConfig

    /// Soft limiter (peak protection) configuration.
    public var limiter: LimiterConfig

    public init(
        dcOffset: DCOffsetConfig = .init(),
        trailingTrim: TrailingTrimConfig = .init(),
        declick: DeclickConfig = .init(),
        crossfade: CrossfadeConfig = .init(),
        loudness: LoudnessConfig = .init(),
        highPass: HighPassConfig = .init(),
        limiter: LimiterConfig = .init()
    ) {
        self.dcOffset = dcOffset
        self.trailingTrim = trailingTrim
        self.declick = declick
        self.crossfade = crossfade
        self.loudness = loudness
        self.highPass = highPass
        self.limiter = limiter
    }
}

// MARK: - Stage Configs

/// DC offset removal configuration.
public struct DCOffsetConfig: Codable, Sendable {
    /// Enable/disable DC offset removal.
    public var enabled: Bool

    public init(enabled: Bool = true) {
        self.enabled = enabled
    }
}

/// Trailing silence/noise trim configuration.
///
/// Removes near-silent or low-level tonal artifacts from the end of audio.
/// This is particularly useful for TTS output where the vocoder can produce
/// faint tonal hum after the speech content ends.
public struct TrailingTrimConfig: Codable, Sendable {
    /// Enable/disable trailing trim.
    public var enabled: Bool

    /// RMS threshold for silence detection.
    ///
    /// Samples with RMS below this level are considered "silent" and
    /// will be trimmed from the end. Default: 0.008 (~-42 dBFS).
    /// Lower values are more aggressive (trim more).
    public var rmsThreshold: Float

    /// Window size for RMS calculation in milliseconds.
    ///
    /// Default: 20ms — balances responsiveness with noise immunity.
    public var windowMs: Float

    /// Fade-out duration in milliseconds.
    ///
    /// After trimming, a short fade-out is applied to prevent clicks.
    /// Default: 10ms.
    public var fadeOutMs: Float

    /// Minimum audio to preserve in seconds.
    ///
    /// Prevents over-trimming very short clips. Default: 0.1s.
    public var minPreserveSeconds: Float

    public init(
        enabled: Bool = true,
        rmsThreshold: Float = 0.008,
        windowMs: Float = 20.0,
        fadeOutMs: Float = 10.0,
        minPreserveSeconds: Float = 0.1
    ) {
        self.enabled = enabled
        self.rmsThreshold = rmsThreshold
        self.windowMs = windowMs
        self.fadeOutMs = fadeOutMs
        self.minPreserveSeconds = minPreserveSeconds
    }
}

/// De-click (transient pop removal) configuration.
public struct DeclickConfig: Codable, Sendable {
    /// Enable/disable de-click processing.
    public var enabled: Bool

    /// Derivative-to-RMS ratio for click detection.
    ///
    /// Higher values detect fewer clicks (less aggressive).
    /// Default of 8.0 is tuned for TTS artifacts.
    public var threshold: Float

    /// Sliding window size for local RMS computation, in samples.
    ///
    /// Default: 128 samples (~2.7ms at 48kHz).
    public var rmsWindowSize: Int

    /// Maximum consecutive flagged samples to interpolate.
    ///
    /// Wider regions are left untouched (likely intentional transients).
    public var maxClickWidth: Int

    public init(
        enabled: Bool = true,
        threshold: Float = 8.0,
        rmsWindowSize: Int = 128,
        maxClickWidth: Int = 8
    ) {
        self.enabled = enabled
        self.threshold = threshold
        self.rmsWindowSize = rmsWindowSize
        self.maxClickWidth = maxClickWidth
    }
}

/// Crossfade configuration for splice points.
public struct CrossfadeConfig: Codable, Sendable {
    /// Enable/disable crossfading at splice points.
    public var enabled: Bool

    /// Crossfade duration in seconds.
    ///
    /// Default: 15ms — inaudible for speech.
    public var fadeDuration: TimeInterval

    /// Crossfade shape.
    public var fadeShape: FadeShape

    public init(
        enabled: Bool = true,
        fadeDuration: TimeInterval = 0.015,
        fadeShape: FadeShape = .equalPower
    ) {
        self.enabled = enabled
        self.fadeDuration = fadeDuration
        self.fadeShape = fadeShape
    }
}

/// Crossfade shape for splice point processing.
public enum FadeShape: String, Codable, Sendable {
    /// Equal-power crossfade using cos/sin curves.
    ///
    /// Preserves perceived loudness through the transition.
    case equalPower

    /// Linear crossfade.
    ///
    /// Simpler but causes a slight loudness dip at the midpoint.
    case linear
}

/// Loudness normalization (EBU R128) configuration.
public struct LoudnessConfig: Codable, Sendable {
    /// Enable/disable loudness normalization.
    public var enabled: Bool

    /// Target integrated loudness in LUFS.
    ///
    /// - `-23.0`: EBU R128 broadcast standard
    /// - `-16.0`: Streaming/podcast standard
    /// - `-14.0`: YouTube/Spotify loudness target
    public var targetLUFS: Float

    /// Maximum gain applied, in dB.
    ///
    /// Prevents extreme boosting of quiet segments (background noise, breaths).
    public var maxGainDB: Float

    public init(
        enabled: Bool = true,
        targetLUFS: Float = -23.0,
        maxGainDB: Float = 12.0
    ) {
        self.enabled = enabled
        self.targetLUFS = targetLUFS
        self.maxGainDB = maxGainDB
    }
}

/// High-pass filter (subsonic removal) configuration.
public struct HighPassConfig: Codable, Sendable {
    /// Enable/disable the high-pass filter.
    public var enabled: Bool

    /// Cutoff frequency in Hz.
    ///
    /// Default: 20 Hz — removes subsonic content inaudible to humans.
    public var cutoffHz: Float

    /// Filter order.
    ///
    /// - `2`: 12 dB/octave slope (gentle, minimal phase artifacts)
    /// - `4`: 24 dB/octave slope (steeper, more subsonic rejection)
    public var order: Int

    public init(
        enabled: Bool = true,
        cutoffHz: Float = 20.0,
        order: Int = 2
    ) {
        self.enabled = enabled
        self.cutoffHz = cutoffHz
        self.order = order
    }
}

/// Soft limiter (peak protection) configuration.
public struct LimiterConfig: Codable, Sendable {
    /// Enable/disable the soft limiter.
    public var enabled: Bool

    /// Maximum output level in dBFS.
    ///
    /// Default: -1.0 dBFS — leaves 1 dB headroom for lossy codec encoding.
    public var ceilingDB: Float

    /// Soft knee threshold in dBFS.
    ///
    /// Compression begins at this level. Must be below `ceilingDB`.
    public var kneeDB: Float

    /// Gain release time in milliseconds.
    ///
    /// Default: 50ms — prevents "pumping" artifacts.
    public var releaseMs: Float

    public init(
        enabled: Bool = true,
        ceilingDB: Float = -1.0,
        kneeDB: Float = -3.0,
        releaseMs: Float = 50.0
    ) {
        self.enabled = enabled
        self.ceilingDB = ceilingDB
        self.kneeDB = kneeDB
        self.releaseMs = releaseMs
    }
}
