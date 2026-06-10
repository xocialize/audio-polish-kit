import AVFoundation

/// Read WAV files into `[Float]` PCM buffers.
///
/// Uses `AVAudioFile` for format-agnostic reading — supports WAV, AIFF,
/// CAF, and any format AVFoundation can decode.
public struct WAVReader: Sendable {

    /// Read audio from a file URL into a mono Float buffer.
    ///
    /// Multi-channel files are mixed down to mono by averaging channels.
    ///
    /// - Parameter url: URL to the audio file
    /// - Returns: Tuple of (samples, sampleRate)
    /// - Throws: If the file cannot be read or decoded
    public static func read(from url: URL) throws -> (samples: [Float], sampleRate: Int) {
        let file = try AVAudioFile(forReading: url)
        let format = file.processingFormat
        let sampleRate = Int(format.sampleRate)
        let frameCount = AVAudioFrameCount(file.length)
        let channelCount = Int(format.channelCount)

        guard frameCount > 0 else {
            return ([], sampleRate)
        }

        // Read into float buffer
        guard let pcmBuffer = AVAudioPCMBuffer(
            pcmFormat: format,
            frameCapacity: frameCount
        ) else {
            throw WAVIOError.bufferCreationFailed
        }

        try file.read(into: pcmBuffer)

        guard let channelData = pcmBuffer.floatChannelData else {
            throw WAVIOError.noFloatData
        }

        let actualFrames = Int(pcmBuffer.frameLength)

        if channelCount == 1 {
            // Mono: copy directly
            let pointer = channelData[0]
            return (Array(UnsafeBufferPointer(start: pointer, count: actualFrames)), sampleRate)
        } else {
            // Multi-channel: mix down to mono by averaging
            var mono = [Float](repeating: 0, count: actualFrames)
            for ch in 0..<channelCount {
                let chPointer = channelData[ch]
                for i in 0..<actualFrames {
                    mono[i] += chPointer[i]
                }
            }
            let scale = 1.0 / Float(channelCount)
            for i in 0..<actualFrames {
                mono[i] *= scale
            }
            return (mono, sampleRate)
        }
    }
}

/// Errors for WAV I/O operations.
public enum WAVIOError: Error, LocalizedError {
    case bufferCreationFailed
    case noFloatData
    case formatCreationFailed
    case writeFailed(String)

    public var errorDescription: String? {
        switch self {
        case .bufferCreationFailed:
            return "Failed to create PCM buffer"
        case .noFloatData:
            return "Audio buffer does not contain float data"
        case .formatCreationFailed:
            return "Failed to create audio format"
        case .writeFailed(let detail):
            return "WAV write failed: \(detail)"
        }
    }
}
