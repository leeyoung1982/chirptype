import XCTest
@testable import VoiceCore

final class WAVEncoderTests: XCTestCase {
    func testEncodeWAVWritesValid16kMonoPCMHeader() {
        let samples: [Float] = [0.0, 0.5, -0.5, 1.0, -1.0]
        let wav = WAVEncoder.encodeWAV(samples: samples, sampleRate: 16_000)

        XCTAssertEqual(wav.count, 44 + samples.count * 2)
        XCTAssertEqual(String(data: wav.subdata(in: 0..<4), encoding: .ascii), "RIFF")
        XCTAssertEqual(String(data: wav.subdata(in: 8..<12), encoding: .ascii), "WAVE")
        XCTAssertEqual(String(data: wav.subdata(in: 12..<16), encoding: .ascii), "fmt ")
        XCTAssertEqual(String(data: wav.subdata(in: 36..<40), encoding: .ascii), "data")

        XCTAssertEqual(readUInt16LE(wav, offset: 20), 1)      // PCM format
        XCTAssertEqual(readUInt16LE(wav, offset: 22), 1)      // Mono
        XCTAssertEqual(readUInt32LE(wav, offset: 24), 16_000) // Sample rate
        XCTAssertEqual(readUInt16LE(wav, offset: 34), 16)     // Bits per sample
        XCTAssertEqual(readUInt32LE(wav, offset: 40), UInt32(samples.count * 2))
    }

    func testMixDownIgnoresSilentUnusedInterfaceChannels() {
        let activeMic: [Float] = [0.4, -0.4, 0.2, -0.2]
        let silent1: [Float] = [0, 0, 0, 0]
        let silent2: [Float] = [0, 0, 0, 0]
        let silent3: [Float] = [0, 0, 0, 0]

        let mixed = WAVEncoder.mixDownToMono(channels: [activeMic, silent1, silent2, silent3])
        XCTAssertEqual(mixed.count, activeMic.count)
        for i in 0..<activeMic.count {
            XCTAssertEqual(mixed[i], activeMic[i], accuracy: 1e-5)
        }
    }

    func testMixDownIgnoresQuietAnalogNoiseFloorOnUnusedChannels() {
        let activeMic: [Float] = [0.4, -0.4, 0.2, -0.2]
        let noiseFloor1: [Float] = [0.0005, -0.0005, 0.0004, -0.0004]
        let noiseFloor2: [Float] = [-0.0003, 0.0005, -0.0002, 0.0003]
        let noiseFloor3: [Float] = [0.0004, -0.0002, 0.0005, -0.0003]

        let mixed = WAVEncoder.mixDownToMono(channels: [noiseFloor1, noiseFloor2, activeMic, noiseFloor3])
        XCTAssertEqual(mixed.count, activeMic.count)
        for i in 0..<activeMic.count {
            XCTAssertEqual(mixed[i], activeMic[i], accuracy: 1e-4)
        }
    }

    func testResample48kTo16kPreservesDuration() {
        let input = (0..<48_000).map { Float(sin(2.0 * .pi * 440.0 * Double($0) / 48_000.0)) * 0.5 }
        let resampled = WAVEncoder.resampleTo16kHz(samples: input, sourceSampleRate: 48_000)
        XCTAssertEqual(resampled.count, 16_000)
    }

    func testNormalizedRMSBounds() {
        XCTAssertEqual(WAVEncoder.computeNormalizedRMS(samples: []), 0)
        XCTAssertEqual(WAVEncoder.computeNormalizedRMS(samples: [0, 0, 0, 0]), 0)
        let loud = WAVEncoder.computeNormalizedRMS(samples: Array(repeating: 0.8, count: 128))
        let quiet = WAVEncoder.computeNormalizedRMS(samples: Array(repeating: 0.02, count: 128))
        XCTAssertGreaterThan(loud, quiet)
        XCTAssertLessThanOrEqual(loud, 1.0)
        XCTAssertGreaterThanOrEqual(quiet, 0.0)
    }

    private func readUInt16LE(_ data: Data, offset: Int) -> UInt16 {
        data.subdata(in: offset..<(offset + 2)).withUnsafeBytes {
            UInt16(littleEndian: $0.load(as: UInt16.self))
        }
    }

    private func readUInt32LE(_ data: Data, offset: Int) -> UInt32 {
        data.subdata(in: offset..<(offset + 4)).withUnsafeBytes {
            UInt32(littleEndian: $0.load(as: UInt32.self))
        }
    }
}
