# Note Translation Implementation Plan

## Objective

Deliver a build-verified, privacy-conscious implementation of PrimalHQ/primal-ios-app#206 that is more maintainable and complete than the existing competing pull requests.

## Phase 1: Confirm Upstream Direction

1. Post the approved technical approach on issue #206 before changing product code.
2. Review the latest main branch and both competing pull requests for reusable ideas without copying unreviewed code.
3. Verify the Apple Translation framework API against the installed Xcode SDK and the app's iOS 16 deployment target.

## Phase 2: Translation Core

1. Add value types for requests, results, provider mode, settings snapshots, and error categories.
2. Add a provider protocol and dependency-injected service.
3. Add Nostr token protection and strict placeholder restoration.
4. Add actor-backed session cache and request cancellation.
5. Add LibreTranslate-compatible provider with injectable `URLSession`.
6. Add Keychain-backed API-key storage.
7. Add the Apple on-device provider when supported by the installed SDK; otherwise preserve the provider boundary and clean fallback.

## Phase 3: Settings and Cell UI

1. Extend Content Display settings with translation enablement, provider, target language, endpoint, and API-key controls.
2. Add a compact inline translation view to feed and thread cells.
3. Reset state on cell reuse and guard results by note ID.
4. Preserve the original rich-text rendering and expose `Show original`, retry, and configuration actions.

## Phase 4: Tests

1. Test settings snapshots and secure-key persistence behavior.
2. Test LibreTranslate request/response and error mapping with a mock URL protocol.
3. Test Nostr placeholder round trips and corruption rejection.
4. Test cache isolation and provider selection.
5. Test stale result and cancellation behavior independently from UIKit where possible.

## Phase 5: Verification

1. Run focused tests.
2. Build and run the app on an iOS Simulator using XcodeBuildMCP.
3. Exercise the settings and inline translation flows.
4. Capture visual evidence and inspect logs for secrets or note contents.
5. Run formatting/diff checks and review the full patch.

## Phase 6: Submission

1. Commit the implementation in focused commits.
2. Push the feature branch to the user's fork.
3. Open a pull request referencing issue #206, disclosing AI assistance, and listing only completed verification.
4. Include the Lightning Bounties closing reference required for reward detection.
5. Monitor CI and address review feedback.
