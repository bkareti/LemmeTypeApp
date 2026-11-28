# Readiness review — E12-S8 Speak any supported language in Cloud mode and get English

Verdict: Ready with notes

| # | Check | Result | Notes |
|---|---|---|---|
| 1 | Value | Pass | The maintainer's stated requirement: in Cloud mode, speak Telugu, Kannada, Hindi, Tamil, English, or a mix, and get English. Today Cloud mode asks for a local Whisper model instead. |
| 2 | Size | Pass | 5 points. Two PRs: `speech-gateway` (route `auto`, Sarvam `unknown`, detected language in the answer) and the app. |
| 3 | Dependencies | Concern | Gateway PR 5 (E12-S7 language codes) is open; the gateway branch builds on it. App E12-S7 and E13-S3 are on `main`. |
| 4 | Acceptance criteria | Pass | Each names a unit test, a gateway test, or MA-82. |
| 5 | Testability on CI | Concern | Sarvam's detection quality needs the real service (`real-provider.test.ts` with the key) and a real iPhone (MA-82). Everything else is faked. |
| 6 | Privacy | Pass | Same audio, same provider, same country, same terms: consent version unchanged. The detected language code is returned to the app and not stored or logged by the gateway. The privacy policy and App Store text name Telugu and must say "Indian languages and English" in the release that turns `auto` on. |
| 7 | Permissions | Pass | None new. |
| 8 | Feasibility | Pass | Sarvam docs: `saaras:v4`, `language_code=unknown` (or omitted) detects the language and returns `language_code` and `language_probability`; `codemix` and `translate` are modes. Combining `unknown` with `translate` is to be confirmed by the real-service test. |
| 9 | Out of scope | Pass | Limiting detection to five languages, showing the detected language, Mac. |
| 10 | Open decisions | Concern | See below. |

## Decisions to record (proposed defaults)

- **Default output:** English (maintainer, 2026-11-29). "As spoken" stays available through the mode's "Text you get".
- **A Cloud choice never runs locally:** recorded as an ADR 0031 addendum; found while tracing this bug (a Cloud session ran on Whisper when Whisper was installed).
- **`auto` in capabilities:** listed as a route; the app reads it as the Cloud engine's detection capability and never offers it as a language.
- **Production switch-on:** the `auto` route is added to production `apps.yaml` only after MA-82 and the real-service test pass. Until then the app shows the Cloud message, not a model download.

## AC → verification map

| Acceptance criterion | Verification |
|---|---|
| Gateway: `auto` → Sarvam `unknown`, `translate`/`codemix`; refused without the route; detected language returned | `speech-gateway/tests/providers.test.ts`, `tests/api.test.ts` |
| App: with `auto` listed the Cloud mode is ready and sends `language=auto`; without it a Cloud reason, no model | `GatewayAutoLanguageTests.anAutomaticRequestSendsAutoOnlyWhenTheGatewayRoutesIt`, `.theEngineDetectsOnlyWhenTheGatewayRoutesAuto`, `LanguageReadinessTests.aCloudChoiceIsNeverAnsweredWithALocalModel`, `CloudSpeechEngineTests.anyLanguageToEnglishIsReadyOnTheCloudEngineOnly` |
| A Cloud mode is never served by a local engine | `CloudEngineSelectionTests.aCloudSessionIsNeverServedByALocalEngine` (fails on `main`: Whisper ran), `.aCloudChoiceThatCannotServeTheRequestIsNeverSwappedForALocalEngine` |
| English speech detected as `en` is not a translation | `GatewayAutoLanguageTests.englishSpeechIsNotTakenForATranslation` |
| `auto` never appears as a language | `GatewayAutoLanguageTests.autoTurnsOnDetectionWithoutBecomingALanguage` |
| Real service, five languages and a mix | `real-provider.test.ts` (needs the key), MA-82 |
| Checks pass | `make test-unit`, `make lint`, `make l10n-check`, gateway `npm test` |
