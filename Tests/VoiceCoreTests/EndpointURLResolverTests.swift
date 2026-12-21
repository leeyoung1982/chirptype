import XCTest
@testable import VoiceCore

final class EndpointURLResolverTests: XCTestCase {
    func testASRURLNormalization() throws {
        XCTAssertEqual(
            try EndpointURLResolver.asrURL(from: "https://example.invalid").absoluteString,
            "https://example.invalid/v1/audio/transcriptions"
        )
        XCTAssertEqual(
            try EndpointURLResolver.asrURL(from: "https://example.invalid/").absoluteString,
            "https://example.invalid/v1/audio/transcriptions"
        )
        XCTAssertEqual(
            try EndpointURLResolver.asrURL(from: "https://example.invalid/v1/").absoluteString,
            "https://example.invalid/v1/audio/transcriptions"
        )
        XCTAssertEqual(
            try EndpointURLResolver.asrURL(from: "https://example.invalid/v1/audio/transcriptions").absoluteString,
            "https://example.invalid/v1/audio/transcriptions"
        )
    }

    func testChatCompletionsURLNormalization() throws {
        XCTAssertEqual(
            try EndpointURLResolver.chatCompletionsURL(from: "http://localhost:11434").absoluteString,
            "http://localhost:11434/v1/chat/completions"
        )
        XCTAssertEqual(
            try EndpointURLResolver.chatCompletionsURL(from: "https://example.invalid/v1").absoluteString,
            "https://example.invalid/v1/chat/completions"
        )
        XCTAssertEqual(
            try EndpointURLResolver.chatCompletionsURL(from: "https://example.invalid/v1/chat/completions").absoluteString,
            "https://example.invalid/v1/chat/completions"
        )
    }

    func testProbeURLsStripEndpointSuffixes() {
        let urls = EndpointURLResolver.probeURLs(from: "https://example.invalid/v1/audio/transcriptions")
        XCTAssertEqual(urls.map(\.absoluteString), [
            "https://example.invalid/v1/models",
            "https://example.invalid/health"
        ])
    }

    func testInvalidAndEmptyURLsThrow() {
        XCTAssertThrowsError(try EndpointURLResolver.asrURL(from: "   ")) { error in
            XCTAssertEqual(error as? EndpointURLError, .emptyBaseURL)
        }
        XCTAssertThrowsError(try EndpointURLResolver.asrURL(from: "not-a-url"))
        XCTAssertThrowsError(try EndpointURLResolver.chatCompletionsURL(from: "ftp://example.invalid"))
    }
}
