import Foundation

public struct CapturedAudio: Sendable {
    public let wavData: Data
    public let durationSeconds: Double
    public let peakRMS: Float
    public let deviceName: String

    public init(wavData: Data, durationSeconds: Double, peakRMS: Float, deviceName: String = "") {
        self.wavData = wavData
        self.durationSeconds = durationSeconds
        self.peakRMS = peakRMS
        self.deviceName = deviceName
    }
}

public enum AudioCaptureError: LocalizedError, Sendable {
    case alreadyRecording
    case notRecording
    case engineStartFailed(String)

    public var errorDescription: String? {
        switch self {
        case .alreadyRecording:
            return "当前正在录音中"
        case .notRecording:
            return "当前没有进行中的录音"
        case .engineStartFailed(let message):
            return "无法启动麦克风采集：\(message)"
        }
    }
}

public protocol AudioInputProvider: AnyObject, Sendable {
    var rmsLevelStream: AsyncStream<Float> { get }
    func availableDevices() -> [AudioDeviceDescriptor]
    func startCapture(preferredDeviceUID: String?) throws
    func stopCapture() throws -> CapturedAudio
    func cancelCapture()
}
