//
//  PrimalTests.swift
//  PrimalTests
//
//  Created by Nikola Lukovic on 20.2.23..
//

import XCTest
@testable import Primal

final class PrimalTests: XCTestCase {
    func testEncryptDecryptDirectMessages() {
        let keypair = NostrKeypair.generate()
        let message = "test"
        
        guard
            let privkey = keypair?.hexVariant.privkey,
            let pubkey = keypair?.hexVariant.pubkey,
            let encrypted = encryptDirectMessage(message, privkey: privkey, pubkey: pubkey),
            let decrypted = decryptDirectMessage(encrypted, privkey: privkey, pubkey: pubkey)
        else { return }
        
        XCTAssertEqual(message, decrypted)
    }

    func testPreferredTranslationLanguageUsesLanguageCode() {
        XCTAssertEqual(
            NoteTranslationSettings.resolvedPreferredLanguage(["zh-Hans-CN"]),
            "zh"
        )
        XCTAssertEqual(
            NoteTranslationSettings.resolvedPreferredLanguage([]),
            "en"
        )
    }

    func testNoteContentProtectorRoundTripsSensitiveContent() throws {
        let text = "Read https://primal.net/p/note1abc and pay lnbc1234567890 #nostr @alice."
        let protector = NoteContentProtector()
        let protected = protector.protect(text)

        XCTAssertNotEqual(protected.text, text)
        XCTAssertEqual(
            try protector.restore(protected.text, replacements: protected.replacements),
            text
        )
    }

    func testNoteContentProtectorRejectsChangedTokens() {
        let protector = NoteContentProtector()
        let protected = protector.protect("Visit https://primal.net now.")
        let changed = protected.text.replacingOccurrences(of: "__PRIMAL_0_PRESERVE__", with: "")

        XCTAssertThrowsError(
            try protector.restore(changed, replacements: protected.replacements)
        ) { error in
            XCTAssertEqual(error as? NoteTranslationError, .protectedContentChanged)
        }
    }

    func testLibreTranslateProviderRestoresProtectedContent() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [NoteTranslationURLProtocol.self]
        let session = URLSession(configuration: configuration)

        NoteTranslationURLProtocol.requestHandler = { request in
            XCTAssertEqual(request.httpMethod, "POST")
            XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/json")

            let body = try XCTUnwrap(request.httpBody)
            let object = try XCTUnwrap(
                JSONSerialization.jsonObject(with: body) as? [String: Any]
            )
            let protectedText = try XCTUnwrap(object["q"] as? String)
            XCTAssertTrue(protectedText.contains("__PRIMAL_0_PRESERVE__"))

            let response = try XCTUnwrap(
                HTTPURLResponse(
                    url: request.url!,
                    statusCode: 200,
                    httpVersion: nil,
                    headerFields: ["Content-Type": "application/json"]
                )
            )
            let data = try JSONSerialization.data(withJSONObject: [
                "translatedText": "Hallo __PRIMAL_0_PRESERVE__",
                "detectedLanguage": ["language": "en"]
            ])
            return (response, data)
        }

        let provider = LibreTranslateNoteTranslationProvider(
            endpointURL: URL(string: "https://example.com/translate")!,
            apiKey: "",
            session: session
        )
        let result = try await provider.translate(
            .init(
                noteID: "note-id",
                text: "Hello https://primal.net",
                targetLanguage: "de"
            )
        )

        XCTAssertEqual(result.translatedText, "Hallo https://primal.net")
        XCTAssertEqual(result.sourceLanguage, "en")
    }
}

private final class NoteTranslationURLProtocol: URLProtocol {
    static var requestHandler: ((URLRequest) throws -> (HTTPURLResponse, Data))?

    override class func canInit(with request: URLRequest) -> Bool {
        true
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        guard let handler = Self.requestHandler else {
            client?.urlProtocol(self, didFailWithError: NoteTranslationError.invalidResponse)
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
