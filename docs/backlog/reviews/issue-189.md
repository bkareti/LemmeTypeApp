# Readiness review — Issue #189 Original, Casual, and Formal on the review screen

Reviewed 2026-12-12 against `main` at `b61714d` and `speech-gateway` `main`.

Verdict: **Needs refinement** (four blockers, each with a proposed fix)

**Resolved 2026-12-12:** the maintainer accepted the split and the proposed fixes. Story A is #189 and story B is #195;
both are ready for development. Story C is #196; it waits for Sarvam's terms for text and a check of the `friendly` tone.
The rest of this review describes #189 as it was before the split.

| # | Check | Result | Notes |
|---|---|---|---|
| 1 | Value | Pass | Beta testers asked for the text as spoken, and for fewer tones. |
| 2 | Size | **Blocker** | Three features in one story: the tone row and default, a Cloud rewriter with a new agreement, and Apple Intelligence help. More than one PR. See the split below. |
| 3 | Dependencies | Pass | E12-S5, E12-S6, and E12-S8 are on `main`. The gateway rewrite (`bkareti/speech-gateway#10`) is merged and was deployed to production on 2026-12-03. The gateway maps `transcribe` to Sarvam `codemix`. |
| 4 | Acceptance criteria | **Blocker** | Original → Casual or Formal cannot work as written for Indian languages (B1). "Formal is the default" has no effect on a fresh install (B2). |
| 5 | Testability on CI | Concern | Fakes cover the logic. Rewrite quality, Apple Intelligence states, and rewriting from the background need a real iPhone (new MA entry). |
| 6 | Privacy | **Blocker** | The Action Button path has no rule for a missing agreement (B3), and raising the gateway's `consentVersion` would record an agreement to the wrong text (B4). |
| 7 | Permissions | Pass | None new. |
| 8 | Feasibility | Concern | iOS may limit Apple's on-device model while the app is in the background, which is where Action Button dictation runs. Check on a device. |
| 9 | Out of scope | Pass | Mac, romanised output, and rewriting Original text are excluded. |
| 10 | Open decisions | Concern | Defaults are proposed below. |

## Blockers

**B1. Original → Casual or Formal has nothing to translate from.**
The pipeline deletes the recording as soon as an ordinary result is ready for review
(`TranscriptionPipeline.process`, `.reviewText`). The gateway's text rewrite is told never to translate, and
Apple's model does not support Telugu, Hindi, Tamil, Kannada, or Malayalam. English can therefore only come from
sending the recording again, and it is gone.
*Proposed fix:* while an Original review in another language is open, keep the recording, as a translation
review already does. Delete it on Copy, Discard, or when the review ends. Ask before the second upload, because
it uses Cloud minutes again.

**B2. The Formal default does nothing on a fresh install.**
A fresh install uses Exact Dictation (`UserDefaultsPreferences.writingMode` defaults to `.exact`), and
`DictationMode.effectiveStyle` is always none for Exact. "Exact Dictation never silently rewrites" is also a
product constraint. There is no "built-in mobile mode" in the code, and tone is stored per mode, so the story
must say how a global default tone and a mode's tone combine.
*Proposed fix:* new iPhone and iPad installs start in Clean Writing with Formal. The default tone applies to modes that
set no style of their own. Exact always starts on Original. People who update keep what they have.

**B3. The Action Button path hands text over without a review.**
`ActionDictationController` passes the result straight to the keyboard, so a Formal default rewrites text the
user has not read, and no alert can be shown because another app is in front.
*Proposed fix:* never ask there. Without an agreement, send nothing and insert the plain English text. The app
shows the alert the next time it is opened.

**B4. Raising the gateway's `consentVersion` is not safe.**
An installed version that sees a new number shows its own old screen ("Only the audio of those recordings is
sent") and then records agreement to the new version. Android shares the same number.
*Proposed fix:* leave the gateway version alone. Store a separate agreement for text on the device, with its own
version. This also answers the open Android question in the story.

## Other gaps

- **English speech needs no upload for Original.** The words before the rewrite are already in memory
  (`DictationReview.original`). Only a translation needs the E12-S6 path.
- **E12-S6 is not offered on a rewritten translation.** `canShowSpokenLanguage` requires `.reviewTranslation`, but
  a Formal default on Telugu ends in `.reviewRewrite`.
- **"Neutral → Original" would break Proper English**, the built-in mode with a neutral tone and grammar correction,
  because Original applies no grammar option. The same is true of custom neutral modes with a format or length.
- **The word "Original" has two meanings on the same screen:** the new choice, and the existing *Show Original*
  button (the text before the rewrite).
- **The tone row is hidden for text that is not English** (`canChangeReviewTone`). It must now show there.
- **Private on-device promise.** The network allowlist, the product brief, the App Store text, and the `TextRewriting`
  contract all say that rewriting, or Local mode, never uses the network. A Cloud rewrite of locally recognised
  English changes that.
- **Release check.** `scripts/verify-ios-appstore.sh` allows exactly Audio Data, Purchases, and Other Usage Data, so it
  will refuse a manifest that also declares text.
- **Provider terms.** Launch gates 1, 2, and 4 in `docs/release/app-store.md` are still Open, and they are written for speech.
  Whether the same retention and training terms cover Sarvam's chat model has not been checked.

## Decisions to record (proposed defaults)

| Decision | Proposed default |
|---|---|
| Neutral modes that correct grammar, change format or length, or give English from another language | Keep working as they do now; no choice is highlighted in the tone row |
| Plain Neutral modes | Original |
| Friendly modes | Casual |
| *Show Original* button | Rename to *Show Before Rewrite* |
| Cloud tone for Casual | The gateway's `friendly`, after checking real results |
| `RewriterAvailability.unavailable` (any other reason) | Treat like an unsupported device: offer Cloud, no setup steps |
| Cloud rewrite longer than 5,000 characters (the gateway's limit) | Show the plain text with the "too long" notice |

## Suggested split

| Order | Story | Contents | Rough points |
|---|---|---|---|
| 1 | **A. Original, Casual, Formal (keep #189)** | Tone row, default tone, mode mapping, keeping the recording (B1, B2). Rewrites on the device only; without Apple Intelligence the plain English is shown with a notice | 8 |
| 2 | **B. Help turning on Apple Intelligence** | Messages for each state, setup steps, language note | 3 |
| 3 | **C. Cloud tones when Apple Intelligence is missing** | Cloud rewriter, agreement for text, "Processed in Cloud" label, Action Button rule (B3, B4), ADR 0018, 0024, 0031, privacy and App Store changes | 8 |

A and B send no new kind of data, so they can ship without waiting for the privacy work in C. Issue #190 (paragraphs
and lists) builds on A.

## AC → verification map

Test names are proposals; none exists yet.

| Acceptance criterion | Story | Verification |
|---|---|---|
| The row shows Original, Casual, Formal | A | iOS UI test |
| Fresh install is Clean Writing with Formal; an update keeps its settings | A | Preferences unit tests |
| Original default sends `transcribe`; scripts are kept | A | `FakeCloudSpeechTransport` unit test; real-service test with `telugu-english.json` |
| Original never builds a style instruction or calls the model | A | Pipeline test with `FakeTextRewriter` |
| Original → Formal on Telugu asks, uploads once, and deletes the recording afterwards | A | Coordinator unit test; `make privacy-check` |
| English speech: Formal → Original makes no request | A | Coordinator unit test |
| Formal → Original → Formal shows the first result without the model | A | Coordinator unit test |
| Saved modes map as decided, and Proper English still corrects grammar | A | Unit tests |
| Copy and keyboard insert deliver the text on screen | A | Coordinator and `ActionDictationController` unit tests |
| Each Apple Intelligence state shows the matching help | B | UI tests with a fake availability; manual check on an iPhone |
| Apple Intelligence ready: no Cloud rewrite request | C | Unit test with a fake transport |
| No agreement to text: no request, including from the Action Button | C | Unit tests asserting zero requests |
| A Cloud result shows the label | C | iOS UI test |
| Not now, offline, or failure: plain English and a notice | C | Unit tests |
| A Cloud rewrite that changes a fact is rejected | C | Unit test through `PreservationChecker` |
| Rewriting from the Action Button works | A, C | Manual check on an iPhone |
