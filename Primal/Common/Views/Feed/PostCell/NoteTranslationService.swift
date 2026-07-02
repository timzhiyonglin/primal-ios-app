//
//  NoteTranslationService.swift
//  Primal
//

import Foundation
import KeychainAccess
import NaturalLanguage
#if canImport(Translation)
import Translation
#endif

extension String {
    static let noteTranslationEnabledKey = "noteTranslationEnabled"
    static let noteTranslationProviderKey = "noteTranslationProvider"
    static let noteTranslationTargetLanguageKey = "noteTranslationTargetLanguage"
    static let noteTranslationEndpointKey = "noteTranslationEndpoint"
}

enum NoteTranslationProviderMode: String, CaseIterable {
    case automatic
    case onDevice
    case libreTranslate

    var title: String {
        switch self {
        case .automatic: "Automatic"
        case .onDevice: "On Device"
        case .libreTranslate: "LibreTranslate"
        }
    }
}

struct NoteTranslationSettingsSnapshot: Hashable {
    let isEnabled: Bool
    let providerMode: NoteTranslationProviderMode
    let targetLanguage: String
    let endpointURL: URL?
    let apiKey: String
}

struct NoteTranslationSettings {
    private static let defaults = UserDefaults.standard
    private static let keychain = Keychain(service: "net.primal.iosapp.NoteTranslation").synchronizable(false)
    private static let apiKeyName = "libretranslate-api-key"

    static var isEnabled: Bool {
        get {
            guard defaults.object(forKey: .noteTranslationEnabledKey) != nil else { return true }
            return defaults.bool(forKey: .noteTranslationEnabledKey)
        }
        set { defaults.set(newValue, forKey: .noteTranslationEnabledKey) }
    }

    static var providerMode: NoteTranslationProviderMode {
        get {
            guard
                let rawValue = defaults.string(forKey: .noteTranslationProviderKey),
                let mode = NoteTranslationProviderMode(rawValue: rawValue)
            else { return .automatic }
            return mode
        }
        set { defaults.set(newValue.rawValue, forKey: .noteTranslationProviderKey) }
    }

    static var targetLanguage: String {
        get {
            if let language = defaults.string(forKey: .noteTranslationTargetLanguageKey), !language.isEmpty {
                return language
            }
            return resolvedPreferredLanguage()
        }
        set { defaults.set(newValue, forKey: .noteTranslationTargetLanguageKey) }
    }

    static var endpointURL: URL? {
        get {
            guard
                let value = defaults.string(forKey: .noteTranslationEndpointKey),
                let url = URL(string: value),
                url.scheme == "https"
            else { return nil }
            return url
        }
        set { defaults.set(newValue?.absoluteString, forKey: .noteTranslationEndpointKey) }
    }

    static var apiKey: String {
        get { (try? keychain.getString(apiKeyName)) ?? "" }
        set {
            if newValue.isEmpty {
                try? keychain.remove(apiKeyName)
            } else {
                try? keychain.set(newValue, key: apiKeyName)
            }
        }
    }

    static var snapshot: NoteTranslationSettingsSnapshot {
        .init(
            isEnabled: isEnabled,
            providerMode: providerMode,
            targetLanguage: targetLanguage,
            endpointURL: endpointURL,
            apiKey: apiKey
        )
    }

    static func resolvedPreferredLanguage(_ preferredLanguages: [String] = Locale.preferredLanguages) -> String {
        guard let preferred = preferredLanguages.first else { return "en" }
        return Locale(identifier: preferred).language.languageCode?.identifier ?? "en"
    }
}

struct NoteTranslationRequest {
    let noteID: String
    let text: String
    let targetLanguage: String
}

struct NoteTranslationResult {
    let translatedText: String
    let sourceLanguage: String?
    let providerName: String
}

enum NoteTranslationError: LocalizedError, Equatable {
    case disabled
    case emptyText
    case missingRemoteConfiguration
    case onDeviceUnavailable
    case languagePairUnavailable
    case authenticationFailed
    case rateLimited
    case networkUnavailable
    case invalidResponse
    case protectedContentChanged

    var errorDescription: String? {
        switch self {
        case .disabled: "Translation is disabled."
        case .emptyText: "There is no text to translate."
        case .missingRemoteConfiguration: "Configure a LibreTranslate endpoint in Settings."
        case .onDeviceUnavailable: "On-device translation is unavailable for this note."
        case .languagePairUnavailable: "This language pair is not available."
        case .authenticationFailed: "The translation service rejected the API key."
        case .rateLimited: "The translation service is busy. Try again shortly."
        case .networkUnavailable: "Translation could not connect to the configured service."
        case .invalidResponse: "The translation service returned an invalid response."
        case .protectedContentChanged: "Translation was stopped to protect links or payment data."
        }
    }
}

protocol NoteTranslationProvider {
    var name: String { get }
    func translate(_ request: NoteTranslationRequest) async throws -> NoteTranslationResult
}

struct NoteContentProtector {
    struct ProtectedText {
        let text: String
        let replacements: [String: String]
    }

    private struct Match {
        let range: NSRange
        let value: String
    }

    private let patterns = [
        #"https?://[^\s]+"#,
        #"nostr:[^\s]+"#,
        #"\b(?:npub1|nprofile1|note1|nevent1|naddr1)[023456789acdefghjklmnpqrstuvwxyz]+"#,
        #"\bln(?:bc|tb|bcrt)[0-9a-z]+"#,
        #"\b(?:bc1|[13])[0-9a-zA-Z]{20,}"#,
        #"(?<!\w)#[\p{L}\p{N}_]+"#,
        #"(?<!\w)@[\p{L}\p{N}_.-]+"#
    ]

    func protect(_ text: String) -> ProtectedText {
        let nsText = text as NSString
        let matches = patterns.flatMap { pattern -> [Match] in
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return [] }
            return regex.matches(in: text, range: NSRange(location: 0, length: nsText.length)).map {
                .init(range: $0.range, value: nsText.substring(with: $0.range))
            }
        }
        .sorted {
            if $0.range.location == $1.range.location {
                return $0.range.length > $1.range.length
            }
            return $0.range.location < $1.range.location
        }

        var nonOverlapping: [Match] = []
        for match in matches {
            guard let previous = nonOverlapping.last else {
                nonOverlapping.append(match)
                continue
            }
            if match.range.location >= previous.range.location + previous.range.length {
                nonOverlapping.append(match)
            }
        }

        var protectedText = text
        var replacements: [String: String] = [:]
        for (index, match) in nonOverlapping.enumerated().reversed() {
            let token = "__PRIMAL_\(index)_PRESERVE__"
            replacements[token] = match.value
            protectedText = (protectedText as NSString).replacingCharacters(in: match.range, with: token)
        }
        return .init(text: protectedText, replacements: replacements)
    }

    func restore(_ text: String, replacements: [String: String]) throws -> String {
        var restored = text
        for (token, value) in replacements {
            guard restored.components(separatedBy: token).count == 2 else {
                throw NoteTranslationError.protectedContentChanged
            }
            restored = restored.replacingOccurrences(of: token, with: value)
        }
        guard !restored.contains("__PRIMAL_") else {
            throw NoteTranslationError.protectedContentChanged
        }
        return restored
    }
}

final class LibreTranslateNoteTranslationProvider: NoteTranslationProvider {
    private struct Payload: Encodable {
        let q: String
        let source = "auto"
        let target: String
        let format = "text"
        let apiKey: String?

        enum CodingKeys: String, CodingKey {
            case q, source, target, format
            case apiKey = "api_key"
        }
    }

    private struct Response: Decodable {
        struct DetectedLanguage: Decodable {
            let language: String?
        }

        let translatedText: String
        let detectedLanguage: DetectedLanguage?
    }

    let name = "LibreTranslate"

    private let endpointURL: URL
    private let apiKey: String
    private let session: URLSession
    private let protector: NoteContentProtector

    init(
        endpointURL: URL,
        apiKey: String,
        session: URLSession = .shared,
        protector: NoteContentProtector = .init()
    ) {
        self.endpointURL = endpointURL
        self.apiKey = apiKey
        self.session = session
        self.protector = protector
    }

    func translate(_ request: NoteTranslationRequest) async throws -> NoteTranslationResult {
        let protected = protector.protect(request.text)
        var urlRequest = URLRequest(url: endpointURL)
        urlRequest.httpMethod = "POST"
        urlRequest.timeoutInterval = 30
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        urlRequest.httpBody = try JSONEncoder().encode(
            Payload(
                q: protected.text,
                target: request.targetLanguage,
                apiKey: apiKey.isEmpty ? nil : apiKey
            )
        )

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: urlRequest)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw NoteTranslationError.networkUnavailable
        }

        guard let httpResponse = response as? HTTPURLResponse else {
            throw NoteTranslationError.invalidResponse
        }
        switch httpResponse.statusCode {
        case 200..<300:
            break
        case 401, 403:
            throw NoteTranslationError.authenticationFailed
        case 429:
            throw NoteTranslationError.rateLimited
        default:
            throw NoteTranslationError.invalidResponse
        }

        guard let decoded = try? JSONDecoder().decode(Response.self, from: data) else {
            throw NoteTranslationError.invalidResponse
        }
        let restored = try protector.restore(decoded.translatedText, replacements: protected.replacements)
        return .init(
            translatedText: restored,
            sourceLanguage: decoded.detectedLanguage?.language,
            providerName: name
        )
    }
}

#if canImport(Translation)
@available(iOS 18.0, *)
final class AppleNoteTranslationProvider: NoteTranslationProvider {
    let name = "On Device"

    func translate(_ request: NoteTranslationRequest) async throws -> NoteTranslationResult {
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(request.text)
        guard let sourceCode = recognizer.dominantLanguage?.rawValue else {
            throw NoteTranslationError.languagePairUnavailable
        }

        let source = Locale.Language(identifier: sourceCode)
        let target = Locale.Language(identifier: request.targetLanguage)
        let status = await LanguageAvailability().status(from: source, to: target)
        guard status == .installed else {
            throw status == .unsupported
                ? NoteTranslationError.languagePairUnavailable
                : NoteTranslationError.onDeviceUnavailable
        }

        let session = TranslationSession(installedSource: source, target: target)
        let response = try await session.translate(request.text)
        return .init(
            translatedText: response.targetText,
            sourceLanguage: sourceCode,
            providerName: name
        )
    }
}
#endif

private final class CachedNoteTranslation {
    let result: NoteTranslationResult

    init(_ result: NoteTranslationResult) {
        self.result = result
    }
}

final class NoteTranslationService {
    static let shared = NoteTranslationService()

    private let cache = NSCache<NSString, CachedNoteTranslation>()
    private let minimumTextLength = 3

    func shouldOfferTranslation(for text: String, settings: NoteTranslationSettingsSnapshot = NoteTranslationSettings.snapshot) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return settings.isEnabled
            && trimmed.count >= minimumTextLength
            && trimmed.rangeOfCharacter(from: .letters) != nil
    }

    func translate(
        noteID: String,
        text: String,
        settings: NoteTranslationSettingsSnapshot = NoteTranslationSettings.snapshot
    ) async throws -> NoteTranslationResult {
        guard settings.isEnabled else { throw NoteTranslationError.disabled }

        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard shouldOfferTranslation(for: trimmed, settings: settings) else {
            throw NoteTranslationError.emptyText
        }

        let request = NoteTranslationRequest(
            noteID: noteID,
            text: trimmed,
            targetLanguage: settings.targetLanguage
        )
        let cacheKey = "\(noteID)|\(settings.hashValue)" as NSString
        if let cached = cache.object(forKey: cacheKey) {
            return cached.result
        }

        let result: NoteTranslationResult
        switch settings.providerMode {
        case .automatic:
            do {
                result = try await translateOnDevice(request)
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                result = try await translateRemotely(request, settings: settings)
            }
        case .onDevice:
            result = try await translateOnDevice(request)
        case .libreTranslate:
            result = try await translateRemotely(request, settings: settings)
        }

        cache.setObject(CachedNoteTranslation(result), forKey: cacheKey)
        return result
    }

    func removeCachedTranslations() {
        cache.removeAllObjects()
    }
}

private extension NoteTranslationService {
    func translateRemotely(
        _ request: NoteTranslationRequest,
        settings: NoteTranslationSettingsSnapshot
    ) async throws -> NoteTranslationResult {
        guard let endpointURL = settings.endpointURL else {
            throw NoteTranslationError.missingRemoteConfiguration
        }
        return try await LibreTranslateNoteTranslationProvider(
            endpointURL: endpointURL,
            apiKey: settings.apiKey
        ).translate(request)
    }

    func translateOnDevice(_ request: NoteTranslationRequest) async throws -> NoteTranslationResult {
        #if canImport(Translation)
        if #available(iOS 18.0, *) {
            return try await AppleNoteTranslationProvider().translate(request)
        }
        #endif
        throw NoteTranslationError.onDeviceUnavailable
    }
}
