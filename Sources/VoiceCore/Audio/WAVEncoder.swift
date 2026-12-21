import Foundation

public enum WAVEncoder {
    public static let targetSampleRate = 16_000

    /// Mixes mono, stereo, or multi-channel audio interface buffers down to mono.
    /// Silent unused channels (e.g. unoccupied XLR inputs on an audio interface)
    /// are excluded from the divisor so active microphone gain is preserved.
    public static func mixDownToMono(channels: [[Float]]) -> [Float] {
        guard let first = channels.first, !first.isEmpty else {
            return []
        }
        if channels.count == 1 {
            return first.map { max(-1.0, min(1.0, $0)) }
        }

        let frameCount = channels.map(\.count).min() ?? 0
        guard frameCount > 0 else { return [] }

        let peaks = channels.map { channel in
            channel.prefix(frameCount).reduce(Float(0)) { max($0, abs($1)) }
        }
        let maxPeak = peaks.max() ?? 0
        let threshold = max(maxPeak * 0.12, 0.001)
        var activeChannels = zip(channels, peaks).compactMap { channel, peak in
            peak >= threshold ? channel : nil
        }
        if activeChannels.isEmpty,
           let loudestIndex = peaks.indices.max(by: { peaks[$0] < peaks[$1] }) {
            activeChannels = [channels[loudestIndex]]
        }
        let source = activeChannels.isEmpty ? [channels[0]] : activeChannels
        let divisor = Float(source.count)

        var output = [Float](repeating: 0, count: frameCount)
        for index in 0..<frameCount {
            var sum: Float = 0
            for channel in source {
                sum += channel[index]
            }
            output[index] = max(-1.0, min(1.0, sum / divisor))
        }
        return output
    }

    public static func resampleTo16kHz(samples: [Float], sourceSampleRate: Double) -> [Float] {
        guard !samples.isEmpty, sourceSampleRate > 0 else {
            return []
        }
        let targetRate = Double(targetSampleRate)
        if abs(sourceSampleRate - targetRate) < 1.0 {
            return samples
        }

        let ratio = sourceSampleRate / targetRate
        let outputCount = max(1, Int((Double(samples.count) / ratio).rounded(.down)))
        var output = [Float](repeating: 0, count: outputCount)
        let lastIndex = samples.count - 1

        for i in 0..<outputCount {
            let sourcePos = Double(i) * ratio
            let lower = min(Int(sourcePos), lastIndex)
            let upper = min(lower + 1, lastIndex)
            let fraction = Float(sourcePos - Double(lower))
            output[i] = samples[lower] + (samples[upper] - samples[lower]) * fraction
        }
        return output
    }

    public static func encodeWAV(samples: [Float], sampleRate: Int = targetSampleRate) -> Data {
        let numChannels: UInt16 = 1
        let bitsPerSample: UInt16 = 16
        let byteRate = UInt32(sampleRate) * UInt32(numChannels) * UInt32(bitsPerSample / 8)
        let blockAlign = numChannels * (bitsPerSample / 8)
        let dataByteCount = UInt32(samples.count * MemoryLayout<Int16>.size)
        let riffChunkSize = 36 + dataByteCount

        var data = Data(capacity: 44 + Int(dataByteCount))
        data.append(contentsOf: [0x52, 0x49, 0x46, 0x46]) // "RIFF"
        appendLittleEndian(riffChunkSize, to: &data)
        data.append(contentsOf: [0x57, 0x41, 0x56, 0x45]) // "WAVE"
        data.append(contentsOf: [0x66, 0x6D, 0x74, 0x20]) // "fmt "
        appendLittleEndian(UInt32(16), to: &data)         // PCM chunk size
        appendLittleEndian(UInt16(1), to: &data)          // PCM audio format
        appendLittleEndian(numChannels, to: &data)
        appendLittleEndian(UInt32(sampleRate), to: &data)
        appendLittleEndian(byteRate, to: &data)
        appendLittleEndian(blockAlign, to: &data)
        appendLittleEndian(bitsPerSample, to: &data)
        data.append(contentsOf: [0x64, 0x61, 0x74, 0x61]) // "data"
        appendLittleEndian(dataByteCount, to: &data)

        for sample in samples {
            let clamped = max(-1.0, min(1.0, sample))
            let scaled = clamped >= 0 ? clamped * 32767.0 : clamped * 32768.0
            let intSample = Int16(scaled.rounded())
            appendLittleEndian(intSample, to: &data)
        }
        return data
    }

    /// Computes normalized RMS energy mapped to [0, 1] suitable for HUD waveforms
    /// and future level-edge hardware triggers.
    public static func computeNormalizedRMS(samples: [Float]) -> Float {
        guard !samples.isEmpty else { return 0 }
        var sumSquares: Double = 0
        for sample in samples {
            let value = Double(sample)
            sumSquares += value * value
        }
        let rms = sqrt(sumSquares / Double(samples.count))
        guard rms > 0.0005 else { return 0 }
        let db = 20.0 * log10(rms)
        let normalized = (db + 55.0) / 48.0
        return Float(max(0.0, min(1.0, normalized)))
    }

    private static func appendLittleEndian<T: FixedWidthInteger>(_ value: T, to data: inout Data) {
        var little = value.littleEndian
        withUnsafeBytes(of: &little) { bytes in
            data.append(contentsOf: bytes)
        }
    }
}
