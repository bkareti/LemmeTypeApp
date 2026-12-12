# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project

LemmeType is a privacy-first macOS menu-bar voice-writing app (global shortcut →
record → local transcription → optional cleanup → insert text at the cursor of
the previously focused app). Epics 1–5, 9, and 10 are complete: foundation,
local transcription and delivery, context-aware writing and voice editing,
personalization and modes, model management and performance, multilingual
dictation and speech-to-English, and tone and style rewriting. Epics 6
(privacy, security, and data controls) and 7 (quality, packaging, and release
readiness) are refined into stories in `docs/backlog/` and in progress. Epic 8
(iPhone and iPad companion) is refined into ten stories in
`docs/backlog/epic-08-ios-companion.md` and its main-app baseline is built (ADR 0027:
Quick Dictation, Copy, Action Button and Shortcuts, `LemmeTypeiOS`); real-device evidence
(E8-S1, E8-S2) and approved thresholds are still pending.

## Project skills — use them

Skills in `.claude/skills/` define how work is done here:

- `story-review` — readiness review of a story before any code is written.
- `macos-development` — the end-to-end workflow for implementing a story.
- `macos-coding-standards` — load before writing or reviewing Swift.
- `pr-review` — review a PR or branch against its story and the standards.
- `release-management` — versioning, archive, notarize, publish, rollback.

## Commands

```bash
make bootstrap   # check Xcode 27 + Homebrew xcodegen/swiftlint
make generate    # regenerate LemmeType.xcodeproj from project.yml
make build       # Debug build
make test        # everything: package tests, LemmeTypeTests, LemmeTypeUITests
make test-unit   # fast: swift test on Packages/LemmeTypeKit
make lint        # swift-format lint --strict + swiftlint --strict
make ci          # what the required CI job runs
make privacy-check  # fail if captured audio was left behind
make network-check  # fail if a file outside docs/security/network-allowlist.txt uses a network API
make security-check # fail on an unreviewed entitlement, usage string, dependency, or Hardened Runtime change
make privacy-docs-check  # fail if the threat model or privacy checklist cites something that no longer exists
make l10n-check     # string catalog is complete and commented; no literal bypasses the module bundle (l10n-update refreshes it)
make docs-check     # release and support docs point at files and make targets that exist
make corpus-check   # corpus script tests and the committed corpus manifests (no audio needed)
make evaluation-check  # evaluation report script tests (fixtures only)
make evaluation     # real Whisper models on the fetched corpus → build/evaluation/report (not CI)
make release-build REHEARSAL=1 && make release-verify REHEARSAL=1  # ad-hoc release archive + checks (see docs/release/runbook.md)
make quality-gate   # every automated check with one summary (UI=1 adds UI tests)
make benchmark   # end-to-end benchmark on this Mac + threshold check (not CI)
make release-check APP=<app|zip>  # thresholds + release-artifact scan
make app-icons   # re-render the Mac and iPhone/iPad app icons from the vector L (needs librsvg)
make build-ios   # the iPhone and iPad app for the iOS Simulator
make test-ios    # its unit tests + the portable package tests on the iOS Simulator
make test-ui-ios # its UI tests on the iOS Simulator, against fakes and scenarios
make evaluation-ios MODEL=whisper-base  # corpus evaluation inside the iPhone app (Simulator or DEVICE=…; not CI)
make ios-appstore-check   # unsigned Release iPhone/iPad archive + App Store checks (docs/release/app-store.md)
make ios-appstore UPLOAD=1  # signed archive, checks, upload to App Store Connect (needs TEAM_ID)
scripts/make-app-store-screenshots.sh  # 6.9-inch iPhone and 13-inch iPad App Store screenshots
make format      # apply swift-format
make run         # build and launch
```

Single tests:

```bash
swift test --package-path Packages/LemmeTypeKit --filter StatusViewModelTests
xcodebuild -project LemmeType.xcodeproj -scheme LemmeType -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath build/DerivedData test -only-testing:LemmeTypeTests/AppCompositionTests
```

## Architecture

- `project.yml` (XcodeGen) is the source of truth; `LemmeType.xcodeproj` is
  generated and gitignored. Run `make generate` after adding files to `App/`.
  Build settings live in `Config/*.xcconfig`; version only in `Config/Version.xcconfig`.
- Feature code lives in the local package `Packages/LemmeTypeKit`, one target per
  module: `Domain` (models, protocols, state, no OS frameworks), `Support`
  (`Log`, `BuildInfo`, `UserDefaultsPreferences`; depends on Domain), platform modules `Audio` / `Permissions` / `Shortcuts` /
  `Lifecycle` / `Recognition` / `ModelAssets` / `Delivery` / `Editing` / `Updates` / `Subscriptions` (depend on Domain + Support), `UI` (SwiftUI, depends on Domain + Support only),
  and `TestSupport` (fakes, plus the Debug-only `DictationBenchmark` and evaluation
  harness: `EvaluationRunner`, `FileAudioSource`, `AudioClip`, `TranscriptScore`, and the
  corpus `CorpusManifest`/`CorpusItem`, `CorpusEvaluation` → `EvaluationReport`, and the
  mode scores `NumberNormalizer`, `TranslationScore` (chrF + `PreservationChecker`), `StyleResult`; see `docs/testing/evaluation-harness.md`. Corpus
  audio is never committed: `scripts/corpus.py` fetches it to `~/Library/Caches/LemmeTypeCorpus`).
  `EndToEndTests` drives recorder → pipeline → cleaner → delivery (and, for
  Epic 3, shortcut → context reader → formatter/rewriter → delivery) with
  fakes only at the OS edges.
- The app target (`App/LemmeType`) holds only `LemmeTypeApp` and
  `AppComposition`, the single composition root where concrete OS services are
  created, plus `AppDelegate` (single instance) and `AppController` (menu
  actions). The app is an agent (`LSUIElement`) whose only scene is a
  `MenuBarExtra`; Settings is an AppKit window owned by `SettingsWindowController`.
- One `PermissionsModel` (UI module) is shared by onboarding, Settings, and the
  menu; it polls while visible because Accessibility has no change notification.
- Dictation activation: `CarbonHotKeyRegistrar` → `ActivationController`
  (Shortcuts) → `ActivationInterpreter` (Domain, pure: repeats/bounce/modes) →
  `ActivationCommand` (start with captured target / stop / cancel) delivered to
  `AppController.handle(_:)`. UI talks to it via `DictationShortcutControlling`.
  Escape is a hot key only during a session.
- Audio: `AudioSource` (Domain; `AVAudioEngineSource` real, `FakeAudioSource`
  in tests and UI tests) → `AudioCaptureService` actor (permission check,
  resample to 16 kHz mono Float32, level meter, 0600 temp CAF, typed failures)
  → `AsyncStream<AudioCaptureEvent>`. Session files are purged at launch.
- Recording: `RecordingCoordinator` (UI, the only `AudioCapturing` caller)
  serialises commands through `RecorderStateMachine` (Domain, pure transition
  table). Each finished recording becomes a `DictationSession` processed by a
  `DictationProcessing` (`TranscriptionPipeline`, Domain: engine selection →
  recognition → writing mode → `TextDelivering`) in its own task; stale
  results are ignored. Failures that need a decision put the recorder in
  `needsAttention(DictationIssue)` with actions (retry, other engine, copy,
  save audio, discard) and keep the audio until then. The overlay is a
  non-activating `NSPanel` that cannot become key.
- Recognition: engines implement `SpeechRecognitionEngine` (Domain) and are
  always called through `RecognitionRunner`, which guarantees that a not-ready
  engine is never called and a cancelled session never succeeds.
  `FakeRecognitionEngine` and `RecognitionEngineContract` (TestSupport) are the
  fake and the reusable contract check every engine's tests must run.
  Concrete engines live in the `Recognition` module (`AppleSpeechEngine`:
  `SFSpeechRecognizer`, on-device only; Speech Recognition authorization via
  `SpeechRecognitionAuthorizing`, separate from `PermissionKind`;
  `WhisperEngine`: whisper.cpp v1.9.2 binary XCFramework + downloadable
  `base.en`, Apple silicon with ≥ 8 GB only). Third-party notices live in
  `THIRD_PARTY_NOTICES.md` and `App/LemmeType/Credits.rtf` — update both.
  `scripts/run-recognition-benchmark.sh` runs the opt-in benchmark.
  Decoding safeguards (ADR 0028): `WhisperDecoding` holds the whisper.cpp
  settings (non-speech tokens suppressed, fallback at 0.4 and 0.8);
  `NoSpeechGate` uses the start-of-transcript no-speech probability per window
  (`WhisperModel.noSpeechProbabilities`; whisper.cpp's own is ~0 for multilingual
  models); `RepetitionLoop` (Domain) cuts 4+ copies of a phrase.
  `WhisperDecodingDiagnosticsTests` (opt-in) writes per-run decoding metrics.
- Models: `ModelCatalog` (Domain) pins every downloadable file by URL, size,
  and SHA-256. `ModelAssetStore` (ModelAssets) stages, verifies, activates,
  and removes them; `URLSessionModelDownloader` is the only network code in
  the app (lint exception in that file only) and needs a `ModelDownloadConsent`.
  Model management (ADR 0022): the catalog has Whisper Tiny/Base/Small
  (English) with tier, memory, and `ModelFit` per Mac. `WhisperEngine` runs
  the `WhisperModelChoice` (Automatic = first installed in the
  `PerformancePlan` order) with the plan's threads/GPU, and loads only
  `verifiedFile` (SHA-256 once per launch; a modified file is deleted).
  Transient download failures retry twice; quitting pauses downloads.
  `ModelsSettingsModel` backs Settings › Dictation › Models (also profile,
  idle unload). `ModelResidencyController` (Domain) warms up while recording
  and unloads after the idle period or on memory pressure; the recorder marks
  sessions busy/idle. `SystemConditionsMonitor` (Lifecycle) reports memory,
  thermal, and Low Power Mode; `AudioCaptureService` refuses to record with
  < 100 MB free. `ManualClock` (TestSupport) drives timing tests.
- Writing modes (ADR 0014): `TextCleaner` (Domain, pure) is the pipeline's
  `write` step. Exact only
  normalises whitespace; Clean runs ordered, individually switchable
  `CleanupRule`s over tokens, never touching protected spans (numbers, URLs,
  emails, identifiers, quotes). Every change is a `CleanupTransformation`
  naming its rule; `TextCleanerTests` holds the before/after corpus.
- Delivery (ADR 0015): `DictationTextDelivery` (Delivery) validates the
  captured target via `AccessibilityDriving` (Domain; `SystemAccessibilityDriver`
  real, `FakeAccessibilityDriver` in TestSupport), inserts once with
  `kAXSelectedText`, verifies by character count (never reads text), and
  only when insertion verifiably didn't happen uses the
  `ClipboardFallbackPolicy` (paste with change-count-guarded restore via
  `PasteboardAccessing`/`PasteKeystrokePosting`, copy only, or off).
  Changed targets, password fields, and secure input never receive text.
- Cursor context (ADR 0017): `CursorContextReader` (Domain, generic over
  `AccessibilityDriving`) reads ≤240 UTF-16 units before / ≤40 after the
  caret (and, for voice editing, the selection ≤4,000) only inside the
  shortcut handler via `TargetCapturing.captureTarget(purpose:)`. Checks run
  policy → trust → element → password field → secure input first.
  `ContextPolicy`: formatting context off by default, voice editing on,
  user exclusions, built-in sensitive apps. Result rides on
  `ActivationTarget.context` (redacted description); diagnostics get the
  outcome identifier only.
- Context formatting (E3-S3): `ContextFormatter` (Domain, pure) runs after
  the writing mode when the session has formatting context. Exact: spacing
  only; Clean: also continuation case (only `commonWords` are lower-cased),
  mid-sentence period, duplicate punctuation. Each change is a
  `ContextTransformation` naming its `ContextRule`.
- Rewriting (ADR 0018): `TextRewriting` (Domain) via `TextRewritingRunner`;
  `FoundationModelsRewriter` (`Editing`) uses on-device `SystemLanguageModel`
  only, a fresh session per request. `FakeTextRewriter` /
  `TextRewriterContract` in TestSupport; real-model test is opt-in with
  `LEMMETYPE_REAL_REWRITE=1`.
- Voice editing (ADR 0019): `ActivationController` has an optional second
  shortcut (default ⌥⇧Space) → `ActivationCommand.startEditing`;
  `DictationSession.purpose` `.editing` makes the pipeline rewrite the
  captured selection with the spoken instruction. `editingIssue(for:)` lets
  the recorder refuse (`preparing → needsAttention`) before recording;
  delivery refuses if the selection changed. Settings › Context
  (`ContextSettingsModel`) holds the switches, model status, and exclusions.
- Personalization (ADR 0020): `PersonalizationLibrary` (Domain; vocabulary,
  replacements, snippets; validated on every change) is stored by
  `FilePersonalizationStore` (Support; versioned JSON in Application Support,
  0600, unreadable files moved aside) and held by `PersonalizationModel` (UI).
  The recorder snapshots it into `DictationSession.personalization` at start.
  Settings › Dictation (`DictationTabView`) manages it in sections chosen from a
  *Show* menu; the window width is fixed (a new tab or a wide segmented
  control pushes controls off the CI screen).
  Pipeline order: hints → `SnippetMatcher` (whole utterance) → writing mode →
  `Personalizer` (whole words, longest first, one pass) → `ContextFormatter`.
- Dictation modes (ADR 0021): `DictationMode` (Domain) bundles engine,
  language, writing mode + Clean rules, style (personalization, snippets,
  final period), and output (insert / copy only, trailing space). Built-ins
  `exact`/`clean`/`message`/`proper-english`; custom modes and `AppModeRule`s live in the
  personalization library. `AppPreferences.dictationMode` is the default
  (migrates from `writingMode`). `ModeResolver` picks app rule → default at
  activation; `SessionSettings` (UI) captures it into the session.
  `ModesSettingsModel` backs Settings › Dictation › Modes and the menu picker.
  Export/Import/Delete All (`PersonalizationDataControls`) use the archive;
  `PersonalizationEndToEndTests` covers Epic 4 end to end with canaries.
- English-only beta (ADR 0029): `LanguageScope` (Domain) decides what a build
  offers. `Config/Release.xcconfig` adds `ENGLISH_ONLY_RELEASE`, so
  `AppComposition.languageScope` / `IOSComposition.languageScope` pass
  `.englishOnly` to `DictationSettingsModel(languageScope:)` (no Automatic, no
  Hindi/Telugu, `speechOutputChoices == [.original]`, so the "Text you get"
  pickers hide), `ModesSettingsModel(speechOutputs:)`, and `ModelsSettingsModel`
  (catalog filtered by `LanguageScope.lists`). Debug keeps every language.
- Multilingual dictation (ADR 0023): `SpokenLanguages` (Domain; evaluation
  languages en/hi/te plus the stored value `auto`) and `LanguageSupportMatrix`
  (the one source for "validated" vs "evaluation"). Engines declare `tasks`
  (transcribe, translate to English), the `languageDetection` capability, and
  `availability(for: RecognitionNeed)`; `RecognitionRequest` carries the task.
  The catalog has multilingual Whisper Tiny/Base/Small; `WhisperEngine` picks an
  installed model that serves the request (English-only first for English) and
  detects language among the evaluation set, failing as `languageUncertain`
  rather than guessing. Source language and `SpeechOutput` (original/English)
  are independent settings (and mode overrides). `LanguageReadiness` (pure)
  feeds Settings, the menu, and a refusal before recording
  (`DictationProcessing.languageIssue`). Non-English text is written Exact; a
  translation ends in `DictationIssue.reviewTranslation` (Insert, Copy,
  Translate Again, Discard) and is never delivered automatically.
- Tone and style (ADR 0024): `StyleOptions` (tone, format, length, and `correctsGrammar` for E12-S3; Neutral +
  Plain text + Original = no rewrite) on `DictationMode`; `effectiveStyle` is
  none for Exact. `TranscriptionPipeline+Style` runs the fixed
  `StyleInstruction` through `TextRewriting` after personalization and before
  context formatting, rejects results that `PreservationChecker` finds changed
  a fact, and always ends in `DictationOutcome.review` (`DictationReview`:
  rewrite, original, notice). The recorder holds it in memory only
  (`reviewText/reviewOriginal`) with Insert, Use Original, Regenerate (no new
  recognition), Copy, Discard. On iPhone and iPad (#189) the review offers `ToneChoice` (Domain): Original
  (as spoken, never rewritten), Casual, Formal (`Tone.professional`). `HandheldMode` (pure) applies
  `AppPreferences.defaultTone` to modes without a style; `nil` (an updated app, and the Mac) changes nothing; a new
  install gets Clean + Formal (`startHandheldInstall`). `RecordingCoordinator+Review` keeps the first result and calls
  `DictationProcessing.restyle`; `RecordingCoordinator+SpokenLanguage` recognises the recording again when the choice
  needs the other language (`DictationSession.styleOverride`) and keeps both texts in memory. Text that is not
  English ends in `DictationIssue.reviewSpokenText`, which keeps the recording until then; `reviewText` deletes it.
- Cloud speech (ADR 0031, Epic 11, in progress): `SpeechSplitter` cuts long recordings at pauses into
  provider-sized parts, sent one at a time (E11-S2). `CloudSpeechEngine` (Recognition/Cloud) is the one
  vendor-neutral engine, `RecognitionEngineID.cloud`, `ProcessingLocation.cloud`. Everything specific to a
  vendor is one pure `CloudSpeechProvider` (`SarvamProvider`); `CloudSpeechProviderContract` (TestSupport)
  is what a replacement must pass. `URLSessionCloudSpeechTransport` is the third allowlisted network file.
  `EngineSelector` and the pipeline's alternatives never pick it unless it is the preferred engine. The iPhone app registers it in Debug, and in Release only when `LEMMETYPE_RELEASE_SCOPE` is `cloud` and `LEMMETYPE_GATEWAY_HOST` names the production gateway (both in `Config/LemmeTypeiOS.xcconfig`, read from Info.plist; `IOSComposition.offersCloudSpeech`, E13-S8); then `LanguageScope.englishWithCloud` offers English locally plus the Cloud languages the gateway lists (E12-S7, ADR 0031 addendum: `GatewayService` copies `/v1/capabilities` languages into `GatewayLanguages`, which `GatewaySpeechProvider.supportedLanguages` reads and `UserDefaultsCloudLanguageStore` remembers; Telugu until it first answers; candidates are `SpokenLanguages.cloudCandidates` te/hi/ta/kn/ml, and `offers(language:at:)` allows a non-English language only on a `.cloud` engine). A Cloud choice never runs on a local engine: if Cloud cannot serve a request, `EngineSelector` reports it unavailable and `LanguageReadiness` says `cloudCannotServe`, never a model to download (E12-S8, ADR 0031 addendum). When the gateway routes `auto`, `GatewayLanguages.detectsLanguage` gives the Cloud engine language detection (Sarvam `unknown`), `auto` is never offered as a language, and the language Sarvam heard becomes the transcript's spoken language. Version 1.0 is the `cloud` scope (ADR 0031 addendum 2026-11-27; it reverses the Local-only addendum of 2026-11-18): the manifest declares Audio Data, Purchases, and Other Usage Data (`Config/PrivacyInfo-Cloud.xcprivacy` is the source), and the published policy does not name the speech provider. A `local` build hides the paywall's Cloud benefit (`SubscriptionModel.includesCloudSpeech`). `scripts/verify-ios-appstore.sh` checks that the scope, manifest, microphone text, gateway host, and `docs/release/app-store.md` agree, and in the `cloud` scope refuses an Open launch gate (§9). The Mac app does
  not yet (E11-S3). Audio goes to the LemmeType gateway (ADR 0033, E13-S3): `GatewaySpeechProvider` is the provider,
  `GatewayService` (Recognition/Cloud) trades the subscription proof (`SubscriptionProofProviding`, StoreKit in E13-S4) for a
  15-minute token kept in memory, and `GatewayTransport` adds it to each request and replaces a refused one once. There is no
  user key. `CloudSpeechSettingsModel` (UI) owns consent, stored with the gateway's `consentVersion` (a new version asks again, checked when the Cloud settings are shown and before each Cloud dictation, never at launch);
  `GatewayCredentials` (Domain) lets the engine run only with consent to the current version and a subscription.
  `LegacyCloudKeyEraser` (Support) deletes a key an earlier build kept. A Debug build can use a staging token with
  `-LemmeTypeGatewayToken`. The real-service test needs `LEMMETYPE_REAL_CLOUD=1`.
- Subscription (ADR 0034, E13-S4): one monthly StoreKit 2 product (`IOSComposition.subscriptionProductID`, mirrored in
  `Config/LemmeType.storekit`). `StoreKitSubscriptionService` (`Subscriptions`, the only StoreKit importer) implements
  `SubscriptionProviding` (state, product, purchase, restore, manage) and `SubscriptionProofProviding` (the signed
  transaction `GatewayService` shows the gateway). `SubscriptionModel` (UI) backs `PaywallView` and the Settings section;
  price and trial length come only from StoreKit. Tests: pure state mapping in `SubscriptionsTests`, the model with
  `FakeSubscriptionService`, and `StoreKitSubscriptionServiceTests` against `SKTestSession` in the iPhone app's unit tests.
  The dictation gate (E13-S5): `EntitlementPolicy` (Domain, pure) + `EntitlementGate` decide `allowed` / `allowedUnconfirmed`
  (3 days, only while the App Store is out of reach) / `blocked`; `RecordingCoordinator(entitlement:)` asks before every start and refuses with
  `DictationIssue.subscriptionRequired` before the microphone opens (one choke point for the app, Action Button, Shortcuts, keyboard); the
  high-water mark (`UserDefaultsEntitlementLedger`) stops a clock set back; `EntitlementSummary` goes to the App Group for the keyboard.
- Engine/mode selection (ADR 0016): `DictationSettingsModel` (UI) backs
  Settings › Dictation and the status menu. Mode, language, and
  `EnginePreference` are captured when recording starts and stored in the
  session; a not-ready chosen engine is never swapped unless the user turned
  on `fallsBackToReadyEngine`.
- Privacy and data (ADR 0025): `DictationHistoryService` (Domain actor) records
  the final text the user accepted (Insert/Copy) only when `HistoryRetention`
  is on (off by default; with it off the store is never read or written). It is
  fed by `TranscriptionPipeline` after delivery and by `RecordingCoordinator`'s
  Copy path through `DictationHistoryRecording`, and skips voice edits, excluded
  and sensitive apps, empty and oversized results. `FileDictationHistoryStore`
  (Support) keeps `History/history.json` (0600/0700, versioned, unreadable files
  moved aside). Settings › Privacy has an Overview (`PrivacyText`,
  `PermissionExplanation`, Delete All Local Data via `PrivacyOverviewModel`) and
  History (`HistorySettingsModel`). Guardrails: `scripts/check-network-usage.sh`
  (allowlist in `docs/security/network-allowlist.txt`), `OpenSocketProbe` /
  `SocketWatch` (TestSupport) in `NetworkSilenceTests`,
  `scripts/check-security-config.py` (allowlists in `docs/security/`), and
  `scripts/check-privacy-docs.py` for `docs/security/threat-model.md` and
  `privacy-release-checklist.md`. Diagnostics schema changes must update
  `DiagnosticsReportSchemaTests`.
- Release and recovery (ADR 0026, Epic 7): `scripts/build-release.sh` →
  `verify-release.sh` → `notarize-release.sh` (needs the maintainer's Developer ID and
  `NOTARY_PROFILE`; a `--rehearsal` build is ad hoc and never shipped);
  `docs/release/{runbook,beta-program,rollback}.md`. The `Updates` module is the only
  other network code besides opt-in cloud speech (ADR 0031): `GitHubReleaseFeed` makes one anonymous GET for release metadata
  (user-started or opt-in weekly, never during a session); `UpdateChecker` decides what
  it means; the app never downloads or runs a release. `LaunchSentinel` (Lifecycle)
  leaves a marker that a normal quit removes, so `AppController.beginRun/endRun` can show
  a one-time notice after a crash. `AboutModel` copies support info or opens a prefilled
  issue; `DiagnosticsReport` schema 2 adds `SupportSnapshot` fields.
- iPhone and iPad (ADR 0027, Epic 8): one app target `LemmeTypeiOS` (`App/LemmeTypeiOS`,
  composition root `IOSComposition`) in the same package. macOS-only code is behind
  `#if os(macOS)` (`Domain` and `Support` have no platform conditionals; `Shortcuts` is empty
  on iOS). iOS adds `AVAudioSessionSource` (Audio), `UIPasteboardWriter` (Delivery), and the
  views under `UI/Mobile` (`QuickDictationModel`, `QuickDictationView`, `MobileSettingsView`).
  Delivery is an explicit expiring local-only **Copy** after a review: `TranscriptionPipeline`'s
  `reviewsEveryResult` ends every dictation in `DictationIssue.reviewText` (audio is deleted
  then), with `NoTargetDelivery` as its delivery. `RecordingLimits.handheld` stops a recording
  at five minutes; `RecordingCoordinator.stopForSystemReason()` ends it when the app leaves the
  foreground. `HardwareProfile.deviceClass` and `HardwareRequirement.handheld` judge model fit
  on phones; `WhisperEngine(availableMemory:)` refuses a load that does not fit. An App Intent
  leaves a one-time `LaunchRequestInbox` request. `DeviceWords` keeps shared text from saying
  "this Mac" on a phone. `HandheldEndToEndTests` covers the path; device steps are MA-66…MA-72.
  First-run setup guide (E8-S10): `SetupGuideModel` (UI, portable) + `SetupGuideView` (UI/Mobile, full
  screen from `MobileRootView`): Welcome → Microphone (only Continue before the prompt) → How LemmeType
  listens (`ModelsSettingsModel.suggestedModel`, Apple Speech, Cloud via `CloudSpeechConsentView`) →
  Dictate in any app (`AnyAppSetupCards`, also in Settings; iPhone only) → All set. Shown on a fresh
  install (`hasCompletedOnboarding` false and the microphone never asked), replayed from Settings › About;
  `SubscriptionModel.holdOneTimeOffer()` keeps the paywall until it ends. Animations are SwiftUI only
  (`SetupIllustrations`, `AnyAppIllustrations`) and still with Reduce Motion. UI tests start past it
  unless `-LemmeTypeSetupGuide`; device steps are MA-80.
- Action Button dictation (ADR 0032, Proposed): `DictateAnywhereIntent` (`AudioRecordingIntent` and
  `LiveActivityIntent`; it needs both or iOS ends the app) toggles `ActionDictationController` (UI), which
  drives the normal recorder and pipeline with another app in front and passes the finished text through
  `AppGroupKeyboardHandoffStore` (Support, erased after `KeyboardHandoff.lifetime`) to the `LemmeTypeKeyboard`
  target. The keyboard has typing keys, polls that file, inserts, and has no Full Access, microphone, or
  network. `LemmeTypeiOSWidgets` is the status-only Live Activity. `BackgroundDictationGate` selects a mixable
  audio session and CPU-only Whisper while the app is in the background.
- App Store (iPhone and iPad, ADR 0026 addendum): `docs/release/app-store.md` holds the
  metadata, privacy answers, review notes, and the review-risk checklist.
  `scripts/verify-ios-appstore.sh` checks an archive. Guideline 5.1.1: the first-dictation
  explanation (`QuickDictationView`, "Before You Dictate") has only Continue, then
  `QuickDictationModel` asks for the microphone and, when no engine is ready, Speech
  Recognition. Settings › About (`MobileAboutSection`) links `PublicLinks.privacyPolicy` /
  `support` (pages on lemmetype.com, the `LemmeType-Web` repository on Vercel; the paywall links `termsOfUse`) and shows `Acknowledgements` (bundled `Acknowledgements.txt`, kept equal to
  `THIRD_PARTY_NOTICES.md` by `AcknowledgementsTests`). The Mac app is not on the Mac App
  Store (sandbox vs Accessibility insertion, MA-61).
- App icons: `scripts/make-app-icons.py` draws the "L." mark (geometry measured from
  `Logos/`, jade `#03A58D`) once and renders `Design/AppIcon/*.svg` plus both
  `Assets.xcassets/AppIcon.appiconset` catalogs (Mac 16–512 pt at 1x/2x; iPhone/iPad
  light, dark, tinted). Edit the script and run `make app-icons`; never hand-edit the PNGs.
  The menu-bar glyph is a separate SF Symbol, not part of the icon.
- Diagnostics: components take `any DiagnosticsRecording` (default
  `DiscardingDiagnostics`); the app shares one `DiagnosticsBuffer`. Event names
  and keys must be literals and values typed (`.id(...)` redacts anything that
  isn't a lowercase identifier) — never pass device/app names or text.
- Debug-only launch arguments: `-LemmeTypeUITesting` swaps in `TestSupport`
  fakes; `-LemmeTypeFreshInstall` (with it) starts with onboarding pending and
  nothing granted; `-LemmeTypeShowSettings` opens Settings at launch;
  `-LemmeTypeBenchmark <corpus> <dir>` runs the end-to-end benchmark in the
  live app and quits (`App/LemmeType/AppComposition+Benchmark.swift`). On iOS, `-LemmeTypeUITesting` takes
  scenario arguments (`IOSComposition.UITestScenario`: microphone, interruption, limit, no speech,
  shortcut) and `-LemmeTypeEvaluation <model>` runs the corpus evaluation in the app
  (`IOSComposition+Evaluation.swift`, `scripts/run-ios-evaluation.sh`). XCUITest cannot
  click status-menu items, so UI tests check menu contents only and use these.
- `LemmeTypeTests` is hosted in the app and must not link package products
  (duplicate type copies break `is` checks); Debug disables dead-code stripping
  so the host app exports those symbols.
- Swift 6 language mode, complete strict concurrency, warnings are errors in
  both the app and the package. Unit tests use Swift Testing; UI tests use XCTest.
- Decisions are in `docs/decisions/` (0001 platform baseline: macOS 26, arm64,
  no App Sandbox because Accessibility insertion needs it; 0002 structure;
  0003 menu-bar lifecycle; 0004 permission model; 0005 global shortcut; 0006 audio capture; 0007 recorder and overlay; 0008 diagnostics; 0009 recognition-engine contract; 0010 Apple Speech; 0011 model downloads; 0012 whisper.cpp model; 0013 dictation sessions; 0014 writing modes; 0015 text delivery; 0016 engine and mode selection; 0017 cursor context; 0018 on-device rewriting; 0019 voice editing; 0020 personalization data; 0021 dictation modes; 0022 model management; 0023 multilingual dictation; 0024 tone and style; 0025 privacy data and history; 0026 distribution and updates; 0027 iPhone and iPad companion; 0028 Whisper decoding safeguards; 0029 English-only beta scope; 0030 shared local transcription foundation, Proposed; 0031 cloud speech provider; 0032 Action Button dictation and keyboard, Proposed; 0033 speech gateway, Proposed; 0034 StoreKit subscription, Proposed).

## Planning documents

- `docs/product-brief.md`, `docs/roadmap.md` — scope, non-goals, epic exit criteria.
- `docs/backlog/epic-{01,02,03,04,05,06,07,08,09,10,11,12,13}-*.md` — development-ready stories (source of truth
  for acceptance criteria). Readiness reviews go in `docs/backlog/reviews/`.
- `docs/testing/manual-acceptance.md` — checks that cannot run on CI.
- `docs/testing/insertion-matrix.md` — per-app insertion results and failure evidence.
- `docs/testing/performance-thresholds.md` (+ `.json`) — benchmark metrics and
  the release thresholds (Proposed until a product owner approves).

### CI

`.github/workflows/ci.yml` runs `make ci` steps (lint, build, `test-unit`,
`test-app`, `privacy-check`) as the required job on every PR and push to
`main`, plus a non-blocking `ui-tests` job (`make test-ui`). It uses the
`xcode-27` runner image (public preview), because `macos-26`/`macos-latest` only
have Xcode 26. `make privacy-check` fails if any `.caf/.wav/.m4a` is left under
`$TMPDIR/LemmeType*` or the repo — test temp directories must use the
`LemmeTypeTests-` prefix. Never add artifact uploads that could capture logs or
test results containing user data.

UI tests need macOS UI Automation Mode. Locally it can require authentication
(`automationmodetool`); if XCUITest reports "Timed out while enabling automation
mode", re-enable it yourself. A failing UI assertion can stall for minutes while
XCTest symbolicates (it reads object files in `build/DerivedData`).

### Backlog sync to GitHub

`python3 .github/scripts/sync_backlog.py` creates labels, epic issues, and story
sub-issues on `bkareti/LemmeTypeApp` (needs authenticated `gh`).

- Idempotent by **exact issue title**: renaming a story heading creates a
  duplicate issue; existing issue bodies are never updated.
- The parser relies on structure: `## Epic N — Title` headings (em dash, exactly
  8) then `## Dependency order` in `roadmap.md`; backlog files need
  `## Epic issue body`, `## EN-SM — Title` stories separated by `---`, and a
  final `## Epic N story order` section.
- Epics 9 through 13 are not in `roadmap.md`; they are listed in
  `BACKLOG_ONLY_EPICS` and take their title from the backlog file's
  `# Epic N — Title` heading (first letter capitalised), so 13 epics in total.
- Refined epics are listed in `REFINED_EPICS` (backlog file, story phase
  label, story count: 8 for Epic 1, 10 for Epic 2, 7 for Epic 3, 9 for Epic 4,
  7 for Epic 5, 8 for Epic 6, 9 for Epic 7, 10 for Epic 8, 6 for Epic 9, 5 for Epic 10, 4 for Epic 11, 8 for Epic 12, 8 for Epic 13).
  Epic 8's two original issues are E8-S1 and E8-S2; E8-S2 is the last story in the file.
  Stories carry `platform:macOS` unless the epic is in `EPIC_PLATFORM_LABELS`.
  Adding or removing a story requires updating `STORY_AREA_LABELS` and that count.

## Product constraints that shape implementation

- Local mode is network-silent: no audio, transcript, or cursor context leaves the Mac.
- Never log or persist audio, transcripts, clipboard, or other apps' text; log
  only via `Support.Log` with private interpolation.
- Retention defaults to off; temporary audio is deleted after processing.
- Recording always has visible state and stops on cancel, quit, sleep, or error.
- Exact Dictation never silently rewrites; insertion uses Accessibility first,
  clipboard fallback restores the previous clipboard; nothing is sent automatically.
