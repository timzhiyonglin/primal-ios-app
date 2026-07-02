# Note Translation Design

## Goal

Implement issue #206 as a native, privacy-conscious note translation experience that is more complete and verifiable than the existing competing pull requests.

Users can translate an individual kind-1 note inline, switch between the translated and original text, and configure their target language and translation provider.

## Scope

Included:

- An inline `Translate` action for ordinary kind-1 notes in feed and thread cells.
- A translated/original toggle without replacing the stored Nostr event.
- Device-language default with a user-selectable target language.
- On-device translation when the installed SDK and OS support Apple's Translation framework.
- An explicitly configured LibreTranslate-compatible fallback for unsupported devices or languages.
- Session caching, cancellation for reused cells, structured errors, and focused automated tests.
- A settings section integrated into the existing Content Display settings.

Excluded:

- Automatic translation of every note in a feed.
- Translation of long-form articles, profile metadata, media captions, or quoted embedded notes.
- A Primal backend translation service or Premium billing changes.
- Persisting translated text as a Nostr event.

## User Experience

Eligible note cells show a small `Translate` action directly below the note text. Tapping it enters a loading state and then displays the translated text in the same location. The action changes to `Show original`; tapping it restores the original rendering immediately.

Translation failures remain local to the cell. The original note stays visible and a concise retryable error is shown. Reused cells cancel or ignore stale work so a response can never appear on the wrong note.

Content Display settings gain a `Translation` section with:

- Enable note translation.
- Target language, defaulting to the device's first preferred language.
- Provider mode: Automatic, On Device, or LibreTranslate.
- LibreTranslate endpoint and optional API key fields when that provider is selected.

Automatic mode prefers on-device translation. It uses LibreTranslate only after the user has configured and selected a compatible endpoint; the app does not silently send note contents to a public third-party service.

## Architecture

### Settings

`NoteTranslationSettings` owns enabled state, provider mode, target language, and endpoint configuration. Non-sensitive preferences use the project's existing `UserDefaults` conventions. API keys use Keychain storage rather than `UserDefaults`.

Settings expose immutable snapshots so cache keys and in-flight requests cannot change underneath a translation operation.

### Provider Boundary

`NoteTranslationProvider` defines one async operation:

```swift
func translate(_ request: NoteTranslationRequest) async throws -> NoteTranslationResult
```

Two implementations sit behind this boundary:

- `AppleNoteTranslationProvider`, guarded by compile-time and runtime availability checks. Because the app is UIKit-based, a small SwiftUI `TranslationHostView` embedded in a `UIHostingController` owns the framework translation session and bridges requests back to the provider through async continuations.
- `LibreTranslateNoteTranslationProvider`, using an injected `URLSession`.

`NoteTranslationService` chooses the provider, protects Nostr-specific tokens, applies caching, and maps provider failures into user-facing error categories.

If the installed Xcode SDK cannot compile the Translation framework while preserving the current deployment target, the Apple provider is omitted cleanly and Automatic mode resolves to the explicitly configured LibreTranslate provider. The provider boundary and tests remain unchanged.

### Nostr-Specific Content Protection

Before remote translation, the service replaces content that must remain byte-for-byte stable with placeholders:

- URLs
- `nostr:` references and `npub`/`note` identifiers
- Lightning invoices
- Bitcoin addresses
- hashtags and `@` handles

The service restores and validates every placeholder after translation. A response with missing or duplicated placeholders is rejected instead of showing corrupted payment or identity data.

### Cell Integration

`PostCell` owns a lightweight translation view and a request identity tied to the current note ID. `update(_:)` resets translated state when the cell receives different content. Translation work is cancelled in reuse paths and results are applied only when the request identity still matches.

The feature reuses the existing cell layout and typography. It does not replace `NantesLabel` parsing for the original note.

## Data Flow

1. A cell receives a kind-1 note and evaluates translation eligibility.
2. The user taps `Translate`.
3. The cell builds a request from the note ID, plain text, and a settings snapshot.
4. `NoteTranslationService` checks the session cache.
5. The service selects an available provider and protects structured Nostr content.
6. The provider translates the protected text.
7. The service validates/restores placeholders and caches the result.
8. The cell verifies its request identity and renders the result.

## Error Handling

The service distinguishes:

- Provider unavailable on this OS or for this language pair.
- Missing LibreTranslate configuration.
- Authentication failure.
- Rate limiting.
- Offline/network failure.
- Invalid provider response.
- Placeholder-integrity failure.

Errors never discard or mutate the original content. The UI offers retry where useful and directs the user to Translation settings when configuration is missing.

## Privacy and Security

- On-device translation is preferred and clearly identified.
- Remote translation is opt-in and shows that note text is sent to the configured endpoint.
- API keys are stored in Keychain and are never logged.
- Logs and error descriptions exclude note contents, credentials, and full provider responses.
- URLs, identities, and payment strings are protected from provider rewriting.

## Testing and Verification

Automated tests cover:

- Provider selection and fallback rules.
- Device-language and explicit target-language resolution.
- LibreTranslate request encoding, authentication, decoding, and error mapping.
- Cache hits and provider-specific cache isolation.
- Placeholder round trips and malformed response rejection.
- Cancellation/stale-result protection for reused cell state.
- Settings persistence without exposing API keys in `UserDefaults`.

Before submission:

- Build the app with the repository's supported simulator destination.
- Run the relevant unit tests.
- Exercise translate, show-original, retry, settings, and cell-reuse flows in Simulator.
- Capture screenshots or a short recording for the pull request.
- Run `git diff --check` and inspect the final patch for unrelated changes.

## Submission Strategy

First post a concise technical note on issue #206 explaining the privacy-first provider boundary and full-build/test plan, as requested by the repository's contribution guide. After implementation and verification, submit one focused pull request that references and closes #206 and documents the Lightning Bounties claim.

The pull request will disclose AI assistance and list only validation that was actually run.
