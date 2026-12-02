import AVFAudio
import Foundation

/// Gentle gain for whispered speech, with a smooth limiter instead of hard clipping.
/// Samples remain signed 16-bit little-endian PCM, matching the keyboard capture WAV.
nonisolated enum WhisperAudioProcessor {
    static let defaultGain: Float = 2.4

    /// Linear amplification below the soft-knee threshold; above it, the signal compresses
    /// continuously toward 90% full scale. This preserves quiet consonants without flattening
    /// louder syllable peaks into a square wave.
    private static let knee: Float = 0.65
    private static let kneeWidth: Float = 0.25
    private static let safetyCeiling: Int32 = 30_000

    /// Float-sample equivalent used by the native file normalizer, so whisper gain is
    /// preserved when stereo capture is handed from the app to the speech engine.
    static func amplify(_ sample: Float, gain: Float = defaultGain) -> Float {
        guard sample.isFinite, gain.isFinite, gain > 0 else { return sample }
        let magnitude = min(1, abs(sample))
        let driven = magnitude * gain
        let limited: Float
        if driven <= knee {
            limited = driven
        } else {
            let overKnee = driven - knee
            limited = knee + overKnee / (1 + overKnee / kneeWidth)
        }
        let ceiling = Float(safetyCeiling) / 32_768
        let output = min(ceiling, limited)
        return sample < 0 ? -output : output
    }

    /// Applies the same whisper-only gain to the app's mono recorder file before transcription.
    /// Writes a temporary WAV and atomically replaces the original only after a complete pass.
    static func amplifyFile(at url: URL, gain: Float = defaultGain) throws {
        guard gain.isFinite, gain > 0 else { return }
        let source = try AVAudioFile(forReading: url, commonFormat: .pcmFormatFloat32, interleaved: false)
        let format = source.processingFormat
        guard format.channelCount == 1 else { return }

        let temporaryURL = url.deletingLastPathComponent()
            .appendingPathComponent("\(url.lastPathComponent).whisper-\(UUID().uuidString).wav")
        let backupURL = url.deletingLastPathComponent()
            .appendingPathComponent("\(url.lastPathComponent).original-\(UUID().uuidString)")
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: format.sampleRate,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsFloatKey: false,
        ]

        do {
            let output = try AVAudioFile(
                forWriting: temporaryURL,
                settings: settings,
                commonFormat: .pcmFormatFloat32,
                interleaved: false
            )
            let capacity: AVAudioFrameCount = 4_096
            while true {
                guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity) else {
                    throw CocoaError(.coderInvalidValue)
                }
                try source.read(into: buffer)
                guard buffer.frameLength > 0 else { break }
                guard let channels = buffer.floatChannelData else {
                    throw CocoaError(.coderInvalidValue)
                }
                let samples = channels[0]
                for index in 0..<Int(buffer.frameLength) {
                    samples[index] = amplify(samples[index], gain: gain)
                }
                try output.write(from: buffer)
            }

            let manager = FileManager.default
            try manager.moveItem(at: url, to: backupURL)
            do {
                try manager.moveItem(at: temporaryURL, to: url)
                try manager.removeItem(at: backupURL)
            } catch {
                try? manager.moveItem(at: backupURL, to: url)
                throw error
            }
        } catch {
            try? FileManager.default.removeItem(at: temporaryURL)
            try? FileManager.default.removeItem(at: backupURL)
            throw error
        }
    }

    static func amplify(_ data: Data, gain: Float = defaultGain) -> Data {
        guard data.count >= 2, gain.isFinite, gain > 0 else { return data }

        var bytes = Array(data)
        for offset in stride(from: 0, to: bytes.count - 1, by: 2) {
            let bits = UInt16(bytes[offset]) | (UInt16(bytes[offset + 1]) << 8)
            let sample = Int16(bitPattern: bits)
            let magnitude = abs(Float(sample)) / 32_768
            let driven = magnitude * gain
            let limited: Float
            if driven <= knee {
                limited = driven
            } else {
                let overKnee = driven - knee
                limited = knee + overKnee / (1 + overKnee / kneeWidth)
            }

            let outputMagnitude = Int32((limited * 32_768).rounded())
            let signedOutput = sample < 0 ? -outputMagnitude : outputMagnitude
            let output = UInt16(bitPattern: Int16(
                max(-safetyCeiling, min(safetyCeiling, signedOutput))
            ))
            bytes[offset] = UInt8(truncatingIfNeeded: output)
            bytes[offset + 1] = UInt8(truncatingIfNeeded: output >> 8)
        }
        return Data(bytes)
    }
}
