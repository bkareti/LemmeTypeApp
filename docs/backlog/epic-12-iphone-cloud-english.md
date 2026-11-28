# Epic 12 — English writing from Telugu and English speech on iPhone

## Epic issue body

### Objective

Let someone on iPhone speak Telugu, Telugu mixed with English, or English, and get clean
English text to review and copy.

### Business value

iPhone is the device people have with them when they want to write quickly. Today the
iPhone app has only local Whisper for Telugu, which is too inaccurate to use, and English
dictation does not fix grammar. The cloud engine from Epic 11 already builds for iPhone.

### In scope

| You say | Language to choose | You get | How |
|---|---|---|---|
| Telugu | Telugu | English | Sarvam `translate` (cloud) |
| Telugu mixed with English | Telugu | English | Sarvam `translate` (cloud) |
| English | English | English with corrected grammar | Local recognition, then Apple's on-device model |

- Cloud speech on iPhone: off by default, consent, the user's own API key in the Keychain.
- Two ready-made modes, so the user picks one choice instead of three settings.
- A grammar option for English that keeps the speaker's words and facts.
- On the review screen: change the tone of English text (Casual, Professional), and see a
  cloud translation in the language that was spoken instead (E12-S5, E12-S6).
- Proof on a real iPhone.

### Out of scope

- Typing into other apps from iPhone. Delivery stays review, then Copy (ADR 0027).
- Telugu text as the output of a mode on iPhone. E12-S6 shows it only on request, from a translation review.
- Changing the tone of Telugu or mixed text. Apple's on-device model does not support Telugu, and
  sending text to a cloud model would break ADR 0031's "audio only" rule. Tone is English only.
- Languages other than Telugu and English, until E12-S7 (Hindi, Tamil, Kannada, Malayalam through Cloud).
- One mode that works out the language by itself (not measured; see the readiness review).
- A relay server or a key built into the app (ADR 0031).
- A grammar step after a translation by default: Sarvam's English goes straight to review. The user may
  still choose a tone for it on the review screen (E12-S5), on the device.

### Epic acceptance criteria

- All child stories are accepted.
- With cloud speech off, the iPhone app makes no new network connection.
- Telugu and mixed speech end in the existing review, in English, and nothing is copied until the user taps Copy.
- English grammar correction changes no name, number, date, negation, or commitment; anything else keeps the original text.
- A Release build keeps cloud speech off until every gate in ADR 0031 is closed.

---

## E12-S1 — Connect cloud speech to the iPhone app

**User story**

As an iPhone user who speaks Telugu, I want to turn on cloud speech with my own key so
that my phone can use accurate recognition, knowing my voice leaves the device.

**Scope**

- Shared by iPhone and Mac: `KeychainCloudCredentialStore` (Support; this-device-only, never
  synced), a consent store keyed by provider id, and `CloudSpeechSettingsModel` (UI). If
  E11-S3 is built first, this story reuses them.
- A *Cloud speech* section in `MobileSettingsView`, off by default. Turning it on shows a
  consent sheet naming the provider and host, saying audio goes to India, and listing what is
  never sent. Then the user pastes a key, which is never shown again.
- `IOSComposition` registers `CloudSpeechEngine` with `SarvamProvider`. The registration is
  on in Debug and behind one off-switch in Release until E12-S4.
- `LanguageReadiness` and `LanguageSupportMatrix` learn about `.cloud` rows for Telugu
  (status `evaluation`), so a Cloud choice is judged by the cloud engine and not by Whisper.
- `languageScope`: Release stays English only until the off-switch changes.
- A cloud indicator on the Quick Dictation screen for the whole session.
- Text that says audio stays on the device becomes true in both states: Quick Dictation,
  Privacy and Data, and `NSMicrophoneUsageDescription` (with `docs/security/usage-strings-allowlist.txt`).
- Turning it off, or Delete All, removes the key and consent.

**Acceptance criteria**

- On a fresh install the section is off and no Cloud engine is offered.
- No request is possible without consent for the current provider and a stored key (unit tests with `FakeCloudSpeechTransport`).
- A consent stored for another provider id is not accepted.
- The key is only in the Keychain: canary tests find it in no preferences, export, diagnostics, or log.
- The indicator shows for a cloud session and never for a local one.
- Leaving the app during an upload ends in a typed failure with the recording kept, or in a finished result; never in lost audio with no message.
- Turn-off and Delete All remove the key and consent (unit tests).
- UI tests cover consent, cancel, and turn-off with fakes; VoiceOver labels exist; `make l10n-check` and `make security-check` pass.
- A Release build with the off-switch off shows no cloud option and has no way to reach the transport.

**Dependencies:** E11-S1, ADR 0027, ADR 0029, ADR 0031  
**Estimate:** 8 points

---

## E12-S2 — Turn Telugu and mixed speech into English on iPhone

**User story**

As a Telugu speaker on iPhone, I want to speak Telugu or a Telugu–English mix and get
English text so that I can write in English without typing.

**Scope**

- After consent and a key, offer a custom **Telugu to English (Cloud)** mode: language Telugu,
  output English, engine Cloud. Choosing it from Quick Dictation takes one tap.
- Recordings up to the iPhone's five-minute limit, using E11-S2's parts.
- The result ends in the existing translation review: Copy, Translate Again, Discard.
- *Translate Again* warns that it uploads the recording again.
- Failures show the Epic 11 messages. A failure never switches engine by itself.

**Acceptance criteria**

- A Telugu recording in this mode sends `mode=translate` and `language_code=te-IN`, and ends in `reviewTranslation` with English text (end-to-end test with fakes).
- Nothing reaches the clipboard until the user taps Copy.
- A recording at the five-minute limit is sent in parts, and the text is joined in order.
- With no key, or offline, the user sees the matching message, and the recording is kept for Retry.
- The mode shows as not ready after cloud speech is turned off, and never runs on another engine.

**Dependencies:** E11-S2, E12-S1  
**Estimate:** 5 points

---

## E12-S3 — Correct English grammar on-device

**User story**

As someone dictating in English, I want my grammar corrected without my meaning changing
so that the text is ready to send.

**Scope**

- `StyleOptions` gains `correctsGrammar` (off by default; tolerant decoding, so saved modes keep
  working). A style with it on is not `isNone`, and its `identifier` changes only when it is on.
- `StyleInstruction`: a fixed instruction to correct grammar, spelling, and punctuation only, and
  to keep the speaker's wording otherwise. It is never built from dictated text.
- A built-in **Proper English** mode: English, Clean Writing, `correctsGrammar` on.
- The Modes editor offers the option on iPhone and Mac.
- It uses the existing path: `FoundationModelsRewriter`, `PreservationChecker`, then a review with the original one tap away.
- No cloud: this path ships in Release under the English-only scope.

**Acceptance criteria**

- With the option off, the model is never called and existing modes behave exactly as before (existing tests stay green).
- A saved mode without the new key loads with the option off.
- The instruction is deterministic and contains no dictated text (unit test).
- A rewrite that changes a name, number, date, negation, or commitment is rejected, and the original is offered (unit test with `FakeTextRewriter`).
- On a device without Apple Intelligence, the user gets the cleaned-up text and a clear notice, with no failure.
- Every result ends in a review; nothing is copied automatically.
- An opt-in real-model test covers a fixed set of grammar errors with `LEMMETYPE_REAL_REWRITE=1`.

**Dependencies:** ADR 0024  
**Estimate:** 5 points

---

## E12-S5 — Change the tone of English text on the review screen

**User story**

As someone dictating on iPhone, I want to switch the reviewed English text to Casual or
Professional before I copy it so that the same dictation fits a chat or a work message.

**Scope**

- The review screen shows a tone row: **Neutral**, **Casual**, **Professional**. The selected one
  is the tone of the text on screen (the mode's tone at first).
- Choosing a tone rewrites the words before any rewrite (the dictated or translated English) with
  the mode's style and that tone, through the existing on-device path: `FoundationModelsRewriter`,
  the fixed `StyleInstruction`, and `PreservationChecker`. No recognition runs again and nothing
  goes online.
- Choosing the mode's own tone again shows the first result without calling the model.
- Offered only when the text under review is English (a dictation in English, or a translation to
  English). Never for Telugu or mixed text.
- Shown greyed out with a short reason when Apple Intelligence is not available on the device.
- A rewrite that changes a fact is not used: the words before the rewrite stay, with a notice.
- *Show Original* keeps working after a tone change. Copy copies what is shown.
- iPhone and iPad review screen only; the Mac overlay is unchanged.

**Acceptance criteria**

- Given an English review, when the user chooses Casual, the processor is asked to rewrite the words before any rewrite with tone Casual, and the review shows the result (unit test with a fake processor).
- Given a translation review, when the user changes the tone, the review stays a translation: Translate Again is still offered (unit test).
- Choosing the first tone again shows the first result and calls no model (unit test).
- The tone row is not offered for a review whose language is not English (unit test).
- A rewrite rejected by `PreservationChecker` leaves the words before the rewrite on screen with a notice (pipeline unit test with `FakeTextRewriter`).
- With the rewriter unavailable, the row is disabled and says why (model unit test).
- Copy copies exactly the text on screen, after any tone change (unit test).

**Dependencies:** E12-S3, ADR 0024
**Estimate:** 5 points

---

## E12-S6 — See a cloud translation in the language that was spoken

**User story**

As a Telugu speaker on iPhone, I want to see what I said in Telugu, with English words kept in
English, when the English translation is not what I need, so that I can write to people in Telugu.

**Scope**

- A translation review offers **Show in Telugu** (the session's language name; *Show in Original
  Language* when it is not known). It recognises the same recording again with the task
  *transcribe*; the gateway serves it with Sarvam `codemix` for Telugu (E13-S1).
- Before it sends, a cloud session asks once per review: it uploads the recording again and uses
  allowance. Local engines need no warning.
- The result is reviewed like any dictation, written Exact (ADR 0023). **Show English** goes back to
  the translation at once, without another upload.
- The recording is deleted when the spoken-language text arrives, as for any dictation review
  (E8-S6); Translate Again is then no longer offered.
- If the upload fails (offline, quota, rate limit), the translation stays on screen with a short
  message, and the user can try again.
- No tone row for the spoken-language text (E12-S5 is English only).

**Acceptance criteria**

- Given a translation review, when the user chooses Show in Telugu, the same recording is processed again with output *original* (unit test with a fake processor).
- The spoken-language result is shown, and Show English brings back the translation without processing again (unit test).
- Once the spoken-language text arrives, Translate Again is not offered (unit test).
- When processing fails, the translation is shown again with its choices and a failure message (unit test).
- The tone row is not offered for the spoken-language text (unit test).
- With the cloud engine, the gateway request has `task=transcribe` and `language=te` (provider unit test, existing).
- A cloud session confirms before uploading again (manual check on a device; UI tests cannot drive the dialog here).

**Dependencies:** E12-S2, E13-S1, E13-S3
**Estimate:** 5 points

---

## E12-S4 — Prove it on a real iPhone and close the gates

**User story**

As the product owner, I want evidence from a real iPhone so that we release this only
when it works and its data handling is settled.

**Scope**

- Manual checks with the next free `MA-` numbers on a physical iPhone: Telugu, mixed speech, English grammar, offline, wrong key, used-up credits, leaving the app mid-upload, and turn-off.
- Record the 34-sentence test (`scripts/record-corpus.py`) and add a `translate` result for the mixed sentences, with a person reading a sample for meaning.
- A reviewer reads 20 English grammar results for changed meaning.
- Update the privacy labels, privacy policy, and App Store text for the cloud option.
- Turn on the Release off-switch only when every ADR 0031 gate is closed.

**Acceptance criteria**

- Each manual check is recorded as passed on a named device and OS.
- The human review finds no changed name, number, date, negation, or commitment in the samples.
- Each ADR 0031 gate shows Closed with a link to its evidence, or the off-switch stays off.
- `make quality-gate` and `make test-ios` pass.

**Dependencies:** E12-S1, E12-S2, E12-S3, a written answer from Sarvam, recordings from the maintainer  
**Estimate:** 3 points

---

## E12-S7 — Offer more Indian languages through Cloud speech

**User story**

As an iPhone user who speaks Hindi, Tamil, Kannada, Malayalam, or Telugu, often mixed with
English, I want to choose my language in Cloud speech so that I get my words as English (or in
my language) without typing.

**Scope**

- Cloud speech candidates: Telugu, Hindi, Tamil, Kannada, Malayalam. English stays on the device.
- **The gateway decides which are live.** The app knows the five languages (codes, names in
  English and in their own script), but offers a Cloud language only when the gateway's
  `GET /v1/capabilities` lists it (`languages[].language` and its `tasks`). A language goes live
  by adding its route to `apps.yaml` in the gateway, with no app update.
- `GatewayCapabilities` carries the language list. The app keeps the last list it saw in
  preferences (codes only, no user data), starting from Telugu, and refreshes it when it already
  asks for capabilities (Cloud settings shown, before a Cloud dictation). Never at launch.
- `GatewaySpeechProvider.supportedLanguages` reads that list, so the Cloud engine's descriptor,
  the Language menu, mode editors, and `LanguageReadiness` follow it with no other change.
- `SpokenLanguages` adds Tamil, Kannada, and Malayalam for Cloud only. Local Whisper keeps
  English, Hindi, and Telugu (detection candidates and multilingual model languages do not change).
- `LanguageScope.englishWithCloud` offers English and any Cloud candidate; the Cloud engine's
  list does the real gating.
- `LanguageSupportMatrix` rows for the four new languages on `.cloud`, transcribe and translate,
  status `evaluation`.
- The Cloud speech section names the live languages from the list instead of Telugu alone. The
  paywall keeps "Telugu and more", which stays true whatever is live.
- Gateway (separate repository `speech-gateway`): the Sarvam provider maps `hi`, `ta`, `kn`, `ml`
  to `hi-IN`, `ta-IN`, `kn-IN`, `ml-IN`. Production `apps.yaml` keeps Telugu only; the runbook
  says how to add a route after the language passes its test.
- Docs: ADR 0031 addendum, language support matrix, privacy policy, support page, App Store
  text for the update that ships it, and a short test per language in
  `docs/testing/cloud-speech-evaluation.md`.

**Out of scope**

- Turning a language on in production. Each goes live only after a native speaker reviews
  10 real dictations (mixed with English, and translated), recorded in the evaluation doc.
- Other Indian languages Sarvam serves (Bengali, Marathi, Gujarati, Punjabi, Odia); the same
  steps add them later.
- Automatic language detection through the gateway, and changes to the "Any Language to English
  (Cloud)" mode (a separate check).
- Local Whisper for the new languages; the Mac app.

**Acceptance criteria**

- Given capabilities listing `te` and `hi`, the Language menu offers English, Telugu, and Hindi, and not Tamil, Kannada, or Malayalam (unit test).
- Given a later answer that drops a language, that language is no longer offered; a mode or setting that already uses it stays visible and reports it as not available, and never runs on another engine (unit test).
- The list survives a relaunch, and before any answer arrives only Telugu is offered (unit test with fake preferences).
- A Hindi Cloud dictation sends `language=hi` and the right `task` to the gateway (provider unit test).
- A request for a language the gateway did not list is refused before anything is sent (unit test).
- Whisper's detection candidates and the multilingual model languages are unchanged (unit test).
- The Cloud speech section names the live languages, and `make l10n-check` passes.
- Gateway: Sarvam receives `hi-IN`, `ta-IN`, `kn-IN`, `ml-IN` for those languages, and capabilities list only routed languages (gateway tests).
- `make test-unit`, `make lint`, and the gateway's `npm test` pass.

**Dependencies:** E12-S1, E12-S6, E13-S1, E13-S3
**Estimate:** 5 points

---

## E12-S8 — Speak any supported language in Cloud mode and get English

**User story**

As an iPhone user in Cloud mode, I want to speak Telugu, Kannada, Hindi, Tamil, English, or a mix
of them without choosing a language first, so that I get English text whatever I spoke.

**Scope**

- Gateway (`speech-gateway`): an app may send `language=auto`. The route `auto` in `apps.yaml` decides
  the provider. The Sarvam provider sends `language_code=unknown` (Sarvam detects the language) with
  `mode=translate` for English output and `mode=codemix` for "as spoken". The response adds the
  language Sarvam detected (`language`, two letters, or absent). Capabilities list `auto` like any
  other route.
- App: the gateway listing `auto` turns on language detection for the Cloud engine
  (`GatewaySpeechProvider.detectsLanguage`). `auto` is not a language: it never appears in the
  Language menu. A Cloud request for Automatic sends `language=auto`; the detected language becomes
  the transcript's spoken language, so English speech is not shown as a translation.
- The "Any Language to English (Cloud)" mode keeps Automatic and English output, and now runs on Cloud.
- **A Cloud choice never turns into a local engine.** When the chosen engine is Cloud and it cannot
  serve the request (no `auto` route, a language not listed, no consent or subscription),
  `LanguageReadiness` reports a Cloud reason, never "download a model", and the pipeline never runs a
  local engine for it (ADR 0031). Today `EngineSelector` treats a chosen engine that cannot serve the
  request as Automatic, which led to "Needs the Whisper Base (Multilingual) model" in Cloud mode.
- Production `apps.yaml` gets the `auto` route only after the real-service checks below pass.

**Out of scope**

- Restricting what Sarvam may detect to the five languages (Sarvam detects 22 plus English; the
  output is English either way).
- Showing the detected language on the review screen.
- The Mac app; local Whisper detection.

**Acceptance criteria**

- Gateway: `language=auto` reaches Sarvam as `language_code=unknown` with `mode=translate` for the
  translate task and `mode=codemix` for transcribe; without an `auto` route it is refused as
  `unsupported_language`; the detected language is returned when Sarvam gives one (gateway tests).
- App: with `auto` listed, the Cloud mode is ready and its request sends `language=auto`; without it,
  the Cloud mode reports a Cloud reason and no local model (unit tests).
- A Cloud mode is never served by a local engine, even when a Whisper model is installed (unit test).
- English speech detected as `en` with English output is not held as a translation (unit test).
- `auto` never appears in the Language menu or mode editor (unit test).
- Real service, before production: one Telugu, Kannada, Hindi, Tamil, and English sentence and one
  Telugu–English mix each come back as correct English (`real-provider.test.ts` and MA-82).
- `make test-unit`, `make lint`, `make l10n-check`, and the gateway's `npm test` pass.

**Dependencies:** E12-S7 (gateway PR 5), E13-S3
**Estimate:** 5 points

## Epic 12 story order

1. E12-S1
2. E12-S2
3. E12-S3
4. E12-S5
5. E12-S6
6. E12-S4
7. E12-S7
8. E12-S8
