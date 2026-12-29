import Foundation
import os
import XCTest
@testable import VoiceCore

private final class MockURLProtocol: URLProtocol, @unchecked Sendable {
    typealias Handler = @Sendable (URLRequest) throws -> (HTTPURLResponse, Data)

    private static let handlerLock = OSAllocatedUnfairLock<Handler?>(initialState: nil)

    static func setHandler(_ handler: Handler?) {
        handlerLock.withLock { $0 = handler }
    }

    override class func canInit(with request: URLRequest) -> Bool {
        true
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        guard let handler = Self.handlerLock.withLock({ $0 }) else {
            client?.urlProtocol(self, didFailWithError: URLError(.unknown))
            return
        }
        do {
            let (response, data) = try handler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

final class OpenAIPipelineTests: XCTestCase {
    private func makeSession() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        return URLSession(configuration: config)
    }

    override func tearDown() {
        MockURLProtocol.setHandler(nil)
        super.tearDown()
    }

    func testASREngineSendsMultipartFieldsAndOmitsEmptyAuthHeader() async throws {
        MockURLProtocol.setHandler { request in
            XCTAssertEqual(request.url?.absoluteString, "https://example.invalid/v1/audio/transcriptions")
            XCTAssertEqual(request.httpMethod, "POST")
            XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
            let contentType = request.value(forHTTPHeaderField: "Content-Type") ?? ""
            XCTAssertTrue(contentType.hasPrefix("multipart/form-data; boundary="))

            let bodyString = String(data: Self.readBody(from: request), encoding: .utf8) ?? ""
            XCTAssertTrue(bodyString.contains("name=\"model\"\r\n\r\nwhisper-test"))
            XCTAssertTrue(bodyString.contains("name=\"language\"\r\n\r\nzh"))
            XCTAssertTrue(bodyString.contains("name=\"prompt\"\r\n\r\nChirpType, Swift"))
            XCTAssertTrue(bodyString.contains("filename=\"audio.wav\""))

            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            let payload = Data(#"{"text":"你好世界"}"#.utf8)
            return (response, payload)
        }

        let engine = OpenAIASREngine(session: makeSession())
        let transcript = try await engine.transcribe(
            ASRRequest(
                audioWAV: Data("RIFF".utf8),
                language: "zh",
                prompt: "ChirpType, Swift",
                config: EndpointConfig(baseURL: "https://example.invalid", model: "whisper-test", keychainAccount: "asr.test"),
                apiKey: "   "
            )
        )
        XCTAssertEqual(transcript, "你好世界")
    }

    func testTransformEngineIncludesAuthGlossaryAndStripsThinkBlock() async throws {
        MockURLProtocol.setHandler { request in
            XCTAssertEqual(request.url?.absoluteString, "https://example.invalid/v1/chat/completions")
            XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer sk-test-token")

            let bodyData = Self.readBody(from: request)
            let json = try JSONSerialization.jsonObject(with: bodyData) as? [String: Any]
            let messages = json?["messages"] as? [[String: String]] ?? []
            XCTAssertEqual(messages.count, 2)
            XCTAssertTrue(messages[0]["content"]?.contains("ChirpType") == true)
            XCTAssertTrue(messages[0]["content"]?.contains("English") == true)
            XCTAssertEqual(messages[1]["content"], "raw text")
            let templateKwargs = json?["chat_template_kwargs"] as? [String: Bool]
            XCTAssertEqual(templateKwargs?["enable_thinking"], false)

            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            let payload = Data(#"{"choices":[{"message":{"role":"assistant","content":"<think>reasoning</think>\nFinal text."}}]}"#.utf8)
            return (response, payload)
        }

        let mode = VoiceMode(
            name: "En",
            targetLanguage: "English",
            systemPrompt: "Translate cleanly."
        )
        let engine = OpenAITransformEngine(session: makeSession())
        let output = try await engine.transform(
            TransformRequest(
                rawTranscript: "raw text",
                mode: mode,
                glossaryText: "ChirpType\nSwiftUI",
                config: EndpointConfig(baseURL: "https://example.invalid/v1", model: "llm-test", keychainAccount: "llm.test"),
                apiKey: "sk-test-token"
            )
        )
        XCTAssertEqual(output, "Final text.")
    }

    func testTransformEngineWrapsNonTranslationTranscriptAndStripsEchoedTags() async throws {
        MockURLProtocol.setHandler { request in
            let bodyData = Self.readBody(from: request)
            let json = try JSONSerialization.jsonObject(with: bodyData) as? [String: Any]
            let messages = json?["messages"] as? [[String: String]] ?? []
            XCTAssertEqual(messages[1]["content"], "<transcript>\n是不是要加问号\n</transcript>")

            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            let payload = Data(#"{"choices":[{"message":{"role":"assistant","content":"<transcript>是不是要加问号？</transcript>"}}]}"#.utf8)
            return (response, payload)
        }

        let mode = VoiceMode(name: "Agent 指令", targetLanguage: "", systemPrompt: "Format.")
        let engine = OpenAITransformEngine(session: makeSession())
        let output = try await engine.transform(
            TransformRequest(
                rawTranscript: "是不是要加问号",
                mode: mode,
                config: EndpointConfig(baseURL: "https://example.invalid/v1", model: "llm-test", keychainAccount: "llm.test")
            )
        )
        XCTAssertEqual(output, "是不是要加问号？")
    }

    func testTransformEngineRetriesWithoutThinkingKwargsOnStrictGateway400() async throws {
        let attemptsLock = OSAllocatedUnfairLock<Int>(initialState: 0)
        MockURLProtocol.setHandler { request in
            let attempt = attemptsLock.withLock { count -> Int in
                count += 1
                return count
            }
            let bodyData = Self.readBody(from: request)
            let json = try JSONSerialization.jsonObject(with: bodyData) as? [String: Any]

            if attempt == 1 {
                XCTAssertNotNil(json?["chat_template_kwargs"])
                let response = HTTPURLResponse(url: request.url!, statusCode: 400, httpVersion: nil, headerFields: nil)!
                let err = Data(#"{"error":{"message":"Unrecognized request argument supplied: chat_template_kwargs"}}"#.utf8)
                return (response, err)
            } else {
                XCTAssertNil(json?["chat_template_kwargs"])
                let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
                let ok = Data(#"{"choices":[{"message":{"role":"assistant","content":"Clean output."}}]}"#.utf8)
                return (response, ok)
            }
        }

        let engine = OpenAITransformEngine(session: makeSession())
        let output = try await engine.transform(
            TransformRequest(
                rawTranscript: "clean output",
                mode: VoiceMode(name: "Agent", targetLanguage: "", systemPrompt: "Format."),
                config: EndpointConfig(
                    baseURL: "https://example.invalid/v1",
                    model: "strict-model",
                    keychainAccount: "llm.test",
                    disableThinking: true
                )
            )
        )
        XCTAssertEqual(output, "Clean output.")
        XCTAssertEqual(attemptsLock.withLock { $0 }, 2)
    }

    func testASREngineSurfacesHTTPError() async {
        MockURLProtocol.setHandler { request in
            let response = HTTPURLResponse(url: request.url!, statusCode: 503, httpVersion: nil, headerFields: nil)!
            return (response, Data("service unavailable".utf8))
        }

        let engine = OpenAIASREngine(session: makeSession())
        do {
            _ = try await engine.transcribe(
                ASRRequest(
                    audioWAV: Data("WAV".utf8),
                    config: EndpointConfig(baseURL: "https://example.invalid/v1", model: "m", keychainAccount: "a")
                )
            )
            XCTFail("Expected HTTP error")
        } catch let error as PipelineError {
            XCTAssertEqual(error, .httpError(statusCode: 503, body: "service unavailable"))
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    private static func readBody(from request: URLRequest) -> Data {
        if let body = request.httpBody {
            return body
        }
        guard let stream = request.httpBodyStream else {
            return Data()
        }
        stream.open()
        defer { stream.close() }
        var data = Data()
        let bufferSize = 4096
        let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: bufferSize)
        defer { buffer.deallocate() }
        while stream.hasBytesAvailable {
            let count = stream.read(buffer, maxLength: bufferSize)
            if count > 0 {
                data.append(buffer, count: count)
            } else {
                break
            }
        }
        return data
    }
}
