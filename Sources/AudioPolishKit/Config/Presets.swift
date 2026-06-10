import Foundation

extension PolishConfig {

    /// EBU R128 broadcast standard preset.
    ///
    /// All stages enabled, -23 LUFS target, -1 dBFS ceiling.
    /// Suitable for broadcast television and theatrical dubbing.
    public static let broadcast = PolishConfig(
        dcOffset: DCOffsetConfig(enabled: true),
        declick: DeclickConfig(enabled: true, threshold: 8.0, rmsWindowSize: 128, maxClickWidth: 8),
        crossfade: CrossfadeConfig(enabled: true, fadeDuration: 0.015, fadeShape: .equalPower),
        loudness: LoudnessConfig(enabled: true, targetLUFS: -23.0, maxGainDB: 12.0),
        highPass: HighPassConfig(enabled: true, cutoffHz: 20.0, order: 2),
        limiter: LimiterConfig(enabled: true, ceilingDB: -1.0, kneeDB: -3.0, releaseMs: 50.0)
    )

    /// Streaming preset.
    ///
    /// Higher loudness target (-16 LUFS) for streaming platforms.
    /// Wider limiter knee for more transparent limiting.
    public static let streaming = PolishConfig(
        dcOffset: DCOffsetConfig(enabled: true),
        declick: DeclickConfig(enabled: true, threshold: 8.0, rmsWindowSize: 128, maxClickWidth: 8),
        crossfade: CrossfadeConfig(enabled: true, fadeDuration: 0.015, fadeShape: .equalPower),
        loudness: LoudnessConfig(enabled: true, targetLUFS: -16.0, maxGainDB: 12.0),
        highPass: HighPassConfig(enabled: true, cutoffHz: 20.0, order: 2),
        limiter: LimiterConfig(enabled: true, ceilingDB: -1.0, kneeDB: -6.0, releaseMs: 50.0)
    )

    /// Transparent / minimal preset.
    ///
    /// Only essential cleanup: DC offset removal, de-click, and peak limiting.
    /// Loudness normalization and high-pass filter are disabled.
    public static let transparent = PolishConfig(
        dcOffset: DCOffsetConfig(enabled: true),
        declick: DeclickConfig(enabled: true, threshold: 8.0, rmsWindowSize: 128, maxClickWidth: 8),
        crossfade: CrossfadeConfig(enabled: false),
        loudness: LoudnessConfig(enabled: false),
        highPass: HighPassConfig(enabled: false),
        limiter: LimiterConfig(enabled: true, ceilingDB: -1.0, kneeDB: -3.0, releaseMs: 50.0)
    )

    /// Disabled preset — all stages off (passthrough).
    ///
    /// The buffer passes through unchanged. Useful for A/B comparison.
    public static let disabled = PolishConfig(
        dcOffset: DCOffsetConfig(enabled: false),
        declick: DeclickConfig(enabled: false),
        crossfade: CrossfadeConfig(enabled: false),
        loudness: LoudnessConfig(enabled: false),
        highPass: HighPassConfig(enabled: false),
        limiter: LimiterConfig(enabled: false)
    )
}
