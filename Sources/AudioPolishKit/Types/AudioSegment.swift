import Foundation

/// A segment of audio with timing metadata for assembly.
///
/// Used by `polishAndAssemble` to position and crossfade segments
/// into a contiguous output buffer.
public struct AudioSegment: Sendable {
    /// PCM samples at the target sample rate.
    public let samples: [Float]

    /// Position of this segment on the output timeline, in seconds.
    public let startTime: TimeInterval

    /// Duration of the original source segment, in seconds.
    ///
    /// Used for time-stretching calculations (not performed by AudioPolishKit).
    public let originalDuration: TimeInterval

    /// Optional metadata for diagnostics and reporting.
    public let metadata: SegmentMetadata?

    public init(
        samples: [Float],
        startTime: TimeInterval,
        originalDuration: TimeInterval,
        metadata: SegmentMetadata? = nil
    ) {
        self.samples = samples
        self.startTime = startTime
        self.originalDuration = originalDuration
        self.metadata = metadata
    }
}

/// Optional metadata attached to an audio segment.
public struct SegmentMetadata: Sendable {
    /// Speaker identifier from diarization.
    public let speakerID: String?

    /// Emotion label from analysis.
    public let emotion: String?

    /// Segment index in the original sequence.
    public let segmentIndex: Int?

    public init(
        speakerID: String? = nil,
        emotion: String? = nil,
        segmentIndex: Int? = nil
    ) {
        self.speakerID = speakerID
        self.emotion = emotion
        self.segmentIndex = segmentIndex
    }
}
