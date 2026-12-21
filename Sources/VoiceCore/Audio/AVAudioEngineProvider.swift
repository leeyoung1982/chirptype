@preconcurrency import AVFoundation
import AudioToolbox
import CoreAudio
import Foundation
import os

public final class AVAudioEngineProvider: AudioInputProvider, @unchecked Sendable {
    private struct CaptureBufferState {
        var isRecording = false
        var samples: [Float] = []
        var sampleRate: Double = 48_000
        var startedAt: Date?
        var peakRMS: Float = 0
        var lastRMSEmitUptime: TimeInterval = 0
    }

    public let rmsLevelStream: AsyncStream<Float>
    private let rmsContinuation: AsyncStream<Float>.Continuation
    private let stateLock = OSAllocatedUnfairLock(initialState: CaptureBufferState())
    private var engine: AVAudioEngine?

    public init() {
        var continuation: AsyncStream<Float>.Continuation!
        self.rmsLevelStream = AsyncStream(bufferingPolicy: .bufferingNewest(8)) { cont in
            continuation = cont
        }
        self.rmsContinuation = continuation
    }

    public func availableDevices() -> [AudioDeviceDescriptor] {
        AudioDeviceManager.availableInputDevices()
    }

    public func startCapture(preferredDeviceUID: String?) throws {
        let alreadyRecording = stateLock.withLock { $0.isRecording }
        guard !alreadyRecording else {
            throw AudioCaptureError.alreadyRecording
        }

        let newEngine = AVAudioEngine()
        let inputNode = newEngine.inputNode

        // Bind a specific input device on the AUHAL unit before reading inputFormat
        // so we never mutate macOS's global default input device.
        if let uid = preferredDeviceUID,
           !uid.isEmpty,
           let targetDeviceID = AudioDeviceManager.deviceID(forUID: uid),
           let audioUnit = inputNode.audioUnit {
            var deviceID = targetDeviceID
            AudioUnitSetProperty(
                audioUnit,
                kAudioOutputUnitProperty_CurrentDevice,
                kAudioUnitScope_Global,
                0,
                &deviceID,
                UInt32(MemoryLayout<AudioDeviceID>.size)
            )
        }

        let hardwareFormat = inputNode.inputFormat(forBus: 0)
        guard hardwareFormat.sampleRate > 0, hardwareFormat.channelCount > 0 else {
            throw AudioCaptureError.engineStartFailed("当前麦克风设备无有效输入格式")
        }

        stateLock.withLock { state in
            state.isRecording = true
            state.samples.removeAll(keepingCapacity: true)
            state.sampleRate = hardwareFormat.sampleRate
            state.startedAt = Date()
            state.peakRMS = 0
            state.lastRMSEmitUptime = 0
        }

        inputNode.installTap(onBus: 0, bufferSize: 1024, format: nil) { [weak self] buffer, _ in
            self?.processIncomingBuffer(buffer)
        }

        do {
            newEngine.prepare()
            try newEngine.start()
            self.engine = newEngine
        } catch {
            inputNode.removeTap(onBus: 0)
            stateLock.withLock { $0.isRecording = false }
            throw AudioCaptureError.engineStartFailed(error.localizedDescription)
        }
    }

    public func stopCapture() throws -> CapturedAudio {
        let snapshot = teardownAndTakeSnapshot()
        guard let snapshot else {
            throw AudioCaptureError.notRecording
        }

        let resampled = WAVEncoder.resampleTo16kHz(
            samples: snapshot.samples,
            sourceSampleRate: snapshot.sampleRate
        )
        let wavData = WAVEncoder.encodeWAV(samples: resampled, sampleRate: WAVEncoder.targetSampleRate)
        let sampleDuration = snapshot.sampleRate > 0
            ? Double(snapshot.samples.count) / snapshot.sampleRate
            : 0
        let wallDuration = snapshot.startedAt.map { Date().timeIntervalSince($0) } ?? sampleDuration
        let duration = sampleDuration > 0 ? sampleDuration : wallDuration
        return CapturedAudio(wavData: wavData, durationSeconds: duration, peakRMS: snapshot.peakRMS)
    }

    public func cancelCapture() {
        _ = teardownAndTakeSnapshot()
        rmsContinuation.yield(0)
    }

    private func teardownAndTakeSnapshot() -> CaptureBufferState? {
        if let activeEngine = engine {
            activeEngine.inputNode.removeTap(onBus: 0)
            activeEngine.stop()
            engine = nil
        }

        let snapshot = stateLock.withLock { state -> CaptureBufferState? in
            guard state.isRecording else { return nil }
            let captured = state
            state.isRecording = false
            state.samples.removeAll(keepingCapacity: false)
            state.startedAt = nil
            state.peakRMS = 0
            return captured
        }
        rmsContinuation.yield(0)
        return snapshot
    }

    private func processIncomingBuffer(_ buffer: AVAudioPCMBuffer) {
        let frameCount = Int(buffer.frameLength)
        guard frameCount > 0 else { return }

        let monoSamples = extractMonoSamples(from: buffer, frameCount: frameCount)
        guard !monoSamples.isEmpty else { return }

        let rms = WAVEncoder.computeNormalizedRMS(samples: monoSamples)
        let now = ProcessInfo.processInfo.systemUptime
        let shouldEmitRMS = stateLock.withLock { state -> Bool in
            guard state.isRecording else { return false }
            state.samples.append(contentsOf: monoSamples)
            if rms > state.peakRMS {
                state.peakRMS = rms
            }
            if now - state.lastRMSEmitUptime >= 0.033 {
                state.lastRMSEmitUptime = now
                return true
            }
            return false
        }

        if shouldEmitRMS {
            rmsContinuation.yield(rms)
        }
    }

    private func extractMonoSamples(from buffer: AVAudioPCMBuffer, frameCount: Int) -> [Float] {
        let channelCount = Int(buffer.format.channelCount)
        guard channelCount > 0 else { return [] }

        if let floatData = buffer.floatChannelData {
            if buffer.format.isInterleaved {
                let ptr = floatData[0]
                var channels = Array(
                    repeating: [Float](repeating: 0, count: frameCount),
                    count: channelCount
                )
                for frame in 0..<frameCount {
                    for ch in 0..<channelCount {
                        channels[ch][frame] = ptr[frame * channelCount + ch]
                    }
                }
                return WAVEncoder.mixDownToMono(channels: channels)
            } else {
                var channels: [[Float]] = []
                channels.reserveCapacity(channelCount)
                for ch in 0..<channelCount {
                    let channelPointer = floatData[ch]
                    channels.append(Array(UnsafeBufferPointer(start: channelPointer, count: frameCount)))
                }
                return WAVEncoder.mixDownToMono(channels: channels)
            }
        }

        if let int16Data = buffer.int16ChannelData {
            let scale: Float = 1.0 / 32768.0
            var channels: [[Float]] = []
            channels.reserveCapacity(channelCount)
            if buffer.format.isInterleaved {
                let ptr = int16Data[0]
                for ch in 0..<channelCount {
                    var samples = [Float](repeating: 0, count: frameCount)
                    for frame in 0..<frameCount {
                        samples[frame] = Float(ptr[frame * channelCount + ch]) * scale
                    }
                    channels.append(samples)
                }
            } else {
                for ch in 0..<channelCount {
                    let ptr = int16Data[ch]
                    var samples = [Float](repeating: 0, count: frameCount)
                    for frame in 0..<frameCount {
                        samples[frame] = Float(ptr[frame]) * scale
                    }
                    channels.append(samples)
                }
            }
            return WAVEncoder.mixDownToMono(channels: channels)
        }

        return []
    }
}
