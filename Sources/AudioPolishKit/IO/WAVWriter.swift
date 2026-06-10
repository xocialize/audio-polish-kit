import AVFoundation

/// Write `[Float]` PCM buffers to WAV files.
///
/// Produces 32-bit float WAV files compatible with all major audio tools.
public struct WAVWriter: Sendable {

    /// Write a mono Float buffer to a WAV file.
    ///
    /// - Parameters:
    ///   - samples: PCM samples to write
    ///   - sampleRate: Sample rate in Hz
    ///   - url: Output file URL
    /// - Throws: If the file cannot be created or written
    public static func write(samples: [Float], sampleRate: Int, to url: URL) throws {
        guard !samples.isEmpty else { return }

        guard let format = AVAudioFormat(
            commonFormat: .pcmFormatFloat32,
            sampleRate: Double(sampleRate),
            channels: 1,
            interleaved: false
        ) else {
            throw WAVIOError.formatCreationFailed
        }

        let frameCount = AVAudioFrameCount(samples.count)
        guard let buffer = AVAudioPCMBuffer(
            pcmFormat: format,
            frameCapacity: frameCount
        ) else {
            throw WAVIOError.bufferCreationFailed
        }

        buffer.frameLength = frameCount

        guard let channelData = buffer.floatChannelData else {
            throw WAVIOError.noFloatData
        }

        // Copy samples into the buffer
        samples.withUnsafeBufferPointer { srcPtr in
            channelData[0].update(from: srcPtr.baseAddress!, count: samples.count)
        }

        // Write to file
        let file: AVAudioFile
        do {
            file = try AVAudioFile(
                forWriting: url,
                settings: format.settings,
                commonFormat: .pcmFormatFloat32,
                interleaved: false
            )
        } catch {
            throw WAVIOError.writeFailed("Cannot create file: \(error.localizedDescription)")
        }

        do {
            try file.write(from: buffer)
        } catch {
            throw WAVIOError.writeFailed("Cannot write buffer: \(error.localizedDescription)")
        }
    }
}
