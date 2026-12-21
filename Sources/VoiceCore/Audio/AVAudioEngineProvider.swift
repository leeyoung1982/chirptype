import AVFoundation
import CoreAudio
import CoreMedia
import Foundation
import os

/// Audio capture provider backed by AVCaptureSession so arbitrary sample rates
/// (e.g. a 44.1 kHz built-in mic alongside a 48 kHz interface output) and
/// multi-channel interfaces work cleanly without mutating macOS system defaults.
public final class AVAudioEngineProvider: AudioInputProvider, @unchecked Sendable {
    private struct CaptureBufferState {
        var isRecording = false
        var samples: [Float] = []
        var sampleRate: Double = 48_000
        var deviceName: String = ""
        var startedAt: Date?
        var peakRMS: Float = 0
        var lastRMSEmitUptime: TimeInterval = 0
    }

    private final class SampleBufferDelegate: NSObject, AVCaptureAudioDataOutputSampleBufferDelegate, @unchecked Sendable {
        weak var owner: AVAudioEngineProvider?

        init(owner: AVAudioEngineProvider) {
            self.owner = owner
        }

        func captureOutput(
            _ output: AVCaptureOutput,
            didOutput sampleBuffer: CMSampleBuffer,
            from connection: AVCaptureConnection
        ) {
            owner?.processSampleBuffer(sampleBuffer)
        }
    }

    public let rmsLevelStream: AsyncStream<Float>
    private let rmsContinuation: AsyncStream<Float>.Continuation
    private let stateLock = OSAllocatedUnfairLock(initialState: CaptureBufferState())
    private let captureQueue = DispatchQueue(label: "studio.butea.chirptype.audio-capture")
    private var session: AVCaptureSession?
    private var delegate: SampleBufferDelegate?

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

        let targetDevice: AVCaptureDevice?
        if let uid = preferredDeviceUID, !uid.isEmpty, let specific = AVCaptureDevice(uniqueID: uid) {
            targetDevice = specific
        } else {
            targetDevice = AVCaptureDevice.default(for: .audio)
        }

        guard let device = targetDevice else {
            throw AudioCaptureError.engineStartFailed("未找到可用麦克风设备")
        }

        let input: AVCaptureDeviceInput
        do {
            input = try AVCaptureDeviceInput(device: device)
        } catch {
            throw AudioCaptureError.engineStartFailed(error.localizedDescription)
        }

        let newSession = AVCaptureSession()
        let output = AVCaptureAudioDataOutput()
        output.audioSettings = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVLinearPCMBitDepthKey: 32,
            AVLinearPCMIsFloatKey: true,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: true
        ]

        let bufferDelegate = SampleBufferDelegate(owner: self)
        output.setSampleBufferDelegate(bufferDelegate, queue: captureQueue)

        newSession.beginConfiguration()
        guard newSession.canAddInput(input) else {
            newSession.commitConfiguration()
            throw AudioCaptureError.engineStartFailed("无法添加麦克风输入：\(device.localizedName)")
        }
        newSession.addInput(input)

        guard newSession.canAddOutput(output) else {
            newSession.commitConfiguration()
            throw AudioCaptureError.engineStartFailed("无法初始化音频输出采集")
        }
        newSession.addOutput(output)
        newSession.commitConfiguration()

        let deviceName = device.localizedName
        stateLock.withLock { state in
            state.isRecording = true
            state.samples.removeAll(keepingCapacity: true)
            state.sampleRate = 48_000
            state.deviceName = deviceName
            state.startedAt = Date()
            state.peakRMS = 0
            state.lastRMSEmitUptime = 0
        }

        self.delegate = bufferDelegate
        self.session = newSession
        newSession.startRunning()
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
        return CapturedAudio(
            wavData: wavData,
            durationSeconds: duration,
            peakRMS: snapshot.peakRMS,
            deviceName: snapshot.deviceName
        )
    }

    public func cancelCapture() {
        _ = teardownAndTakeSnapshot()
        rmsContinuation.yield(0)
    }

    private func teardownAndTakeSnapshot() -> CaptureBufferState? {
        if let activeSession = session {
            activeSession.stopRunning()
            // Flush any trailing audio buffer callbacks already queued on captureQueue.
            captureQueue.sync {}
            session = nil
            delegate = nil
        }

        let snapshot = stateLock.withLock { state -> CaptureBufferState? in
            guard state.isRecording else { return nil }
            let captured = state
            state.isRecording = false
            state.samples.removeAll(keepingCapacity: false)
            state.deviceName = ""
            state.startedAt = nil
            state.peakRMS = 0
            return captured
        }
        rmsContinuation.yield(0)
        return snapshot
    }

    private func processSampleBuffer(_ sampleBuffer: CMSampleBuffer) {
        guard let formatDesc = CMSampleBufferGetFormatDescription(sampleBuffer),
              let asbdPtr = CMAudioFormatDescriptionGetStreamBasicDescription(formatDesc) else {
            return
        }
        let asbd = asbdPtr.pointee
        let channelCount = Int(asbd.mChannelsPerFrame)
        guard channelCount > 0, asbd.mSampleRate > 0 else { return }

        var listSize = 0
        let sizeStatus = CMSampleBufferGetAudioBufferListWithRetainedBlockBuffer(
            sampleBuffer,
            bufferListSizeNeededOut: &listSize,
            bufferListOut: nil,
            bufferListSize: 0,
            blockBufferAllocator: nil,
            blockBufferMemoryAllocator: nil,
            flags: 0,
            blockBufferOut: nil
        )
        guard sizeStatus == noErr, listSize > 0 else { return }

        let rawPointer = UnsafeMutableRawPointer.allocate(
            byteCount: listSize,
            alignment: MemoryLayout<AudioBufferList>.alignment
        )
        defer { rawPointer.deallocate() }
        let ablPtr = rawPointer.assumingMemoryBound(to: AudioBufferList.self)

        var blockBuffer: CMBlockBuffer?
        let copyStatus = CMSampleBufferGetAudioBufferListWithRetainedBlockBuffer(
            sampleBuffer,
            bufferListSizeNeededOut: nil,
            bufferListOut: ablPtr,
            bufferListSize: listSize,
            blockBufferAllocator: nil,
            blockBufferMemoryAllocator: nil,
            flags: kCMSampleBufferFlag_AudioBufferList_Assure16ByteAlignment,
            blockBufferOut: &blockBuffer
        )
        guard copyStatus == noErr else { return }

        let isFloat = (asbd.mFormatFlags & kAudioFormatFlagIsFloat) != 0
        guard isFloat else { return }
        let isNonInterleaved = (asbd.mFormatFlags & kAudioFormatFlagIsNonInterleaved) != 0

        let abl = UnsafeMutableAudioBufferListPointer(ablPtr)
        let channels = extractFloatChannels(
            from: abl,
            channelCount: channelCount,
            isNonInterleaved: isNonInterleaved
        )
        let monoSamples = WAVEncoder.mixDownToMono(channels: channels)
        guard !monoSamples.isEmpty else { return }

        let rms = WAVEncoder.computeNormalizedRMS(samples: monoSamples)
        let now = ProcessInfo.processInfo.systemUptime
        let shouldEmitRMS = stateLock.withLock { state -> Bool in
            guard state.isRecording else { return false }
            state.sampleRate = asbd.mSampleRate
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

    private func extractFloatChannels(
        from abl: UnsafeMutableAudioBufferListPointer,
        channelCount: Int,
        isNonInterleaved: Bool
    ) -> [[Float]] {
        if isNonInterleaved {
            var channels: [[Float]] = []
            channels.reserveCapacity(abl.count)
            for buffer in abl {
                guard let mData = buffer.mData else { continue }
                let count = Int(buffer.mDataByteSize) / MemoryLayout<Float>.size
                guard count > 0 else { continue }
                let ptr = mData.assumingMemoryBound(to: Float.self)
                channels.append(Array(UnsafeBufferPointer(start: ptr, count: count)))
            }
            return channels
        }

        guard let buffer = abl.first, let mData = buffer.mData else {
            return []
        }
        let totalSamples = Int(buffer.mDataByteSize) / MemoryLayout<Float>.size
        let frameCount = totalSamples / channelCount
        guard frameCount > 0 else { return [] }
        let ptr = mData.assumingMemoryBound(to: Float.self)
        var channels = Array(
            repeating: [Float](repeating: 0, count: frameCount),
            count: channelCount
        )
        for frame in 0..<frameCount {
            for ch in 0..<channelCount {
                channels[ch][frame] = ptr[frame * channelCount + ch]
            }
        }
        return channels
    }
}
