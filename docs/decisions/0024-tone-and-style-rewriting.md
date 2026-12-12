# 0024 — Opt-in tone and style rewriting for new dictation

- Status: Accepted (thresholds Proposed)
- Date: 2026-11-01
- Stories: E10-S1 … E10-S5 (issues #92–#96, epic #83)

## Context

Epic 3 can rewrite *selected* text on request (ADR 0018, 0019). Epic 4's style is
deterministic only and excluded model-based tone changes (ADR 0021). Users now
want newly dictated text turned into a polite email or a short message, with
the option to see and keep the original — including text translated to English
by Epic 9 (ADR 0023).

## Decision

- **Engine** — reuse `TextRewriting` and the Foundation Models rewriter. No new
  engine, model, dependency, or network path. There is no second selected-text
  editor.
- **Choices** (final) — three independent settings saved in a `DictationMode`:
  tone (Neutral, Professional, Friendly, Casual), format (Plain text, Message,
  Email, Bullet list), length (Original, Concise). Neutral + Plain text +
  Original is *no rewrite* and never calls the model. The defaults and all
  built-in modes (Exact, Clean, Message) have no style.
- **Exact bypass** — `DictationMode.effectiveStyle` is none when the writing mode
  is Exact; the editor disables the controls and clears them when Exact is
  chosen. Existing Exact, Clean, and personalization output is unchanged.
- **Migration** — `style` decodes with `decodeIfPresent`, so libraries, archives,
  and exports written before this change load with no style. The archive format
  stays version 1; older builds ignore the extra key.
- **Order** — recognise → write (Exact/Clean) → personalise → **rewrite** →
  context formatting and trailing space. Snippets are delivered as written and
  skip the rewrite.
- **Instruction wording** — fixed text built only from the enumerated choices
  (`StyleInstruction`), never from dictated words. The dictation is the fenced
  passage the rewriter already treats as data (ADR 0018). Dictation that looks
  like an instruction is rewritten as content.
- **Meaning check** — `PreservationChecker` (pure) rejects a result that drops,
  changes, or adds numbers, days/months/relative dates, names, negations,
  commitments (will, must, promise, might, …), links and email addresses, or
  that greets/signs with a name that was not said. It is deliberately
  conservative and cannot judge meaning in general; the preview covers the rest.
  Known gap: a name at the very start of a sentence is not tracked.
- **Review always** — a rewrite ends in a review with Insert, Use Original,
  Regenerate, Copy, and Discard; the original is one click away. Nothing is
  inserted or sent until the user chooses. Regenerate rewrites the same text
  again without recognising the audio again.
- **Failure** — unavailable, refused, too long, failed, or rejected rewrites
  keep the original, show why ("Not rewritten: …"), and never count as a
  successful rewrite. The pre-recording check does not refuse: the speech is
  still worth keeping.
- **Languages** — availability comes from the rewriter per language. For a
  language the model does not support the original is shown with the reason.
- **Privacy** — on device only; the review (rewrite and original) lives in the
  coordinator for the session and is cleared on Insert, Copy, Use Original,
  Discard, cancel, a new session, and the attention timeout. Diagnostics hold the
  style identifier, a flag, a notice identifier, and durations only.

## Evidence

On the development Mac (Apple Intelligence available), the opt-in test
`FoundationModelsStyleTests` ran all 31 style combinations on a synthetic
sentence in about 17 seconds (≈ 0.6 s each) and at least 90 % kept every name,
number, date, negation, and commitment. The first run (80 %) found that an
email instruction forbidding recipient names made the model drop a name that
was spoken; the wording now says to greet only by a name in the passage and to
write no subject line. This is one sentence on one Mac: it is evidence the path
works, not a quality approval.

## Risks and evidence still missing

- Quality on real dictation, many sentences, and several Macs; Foundation
  Models language coverage for Hindi and Telugu is not established (the
  rewriter reports `unsupportedLanguage` and the original is shown).
- Thresholds are Proposed (`docs/testing/style-rewriting.md`).
- iPhone and iPad cannot assume the host app is known (Epic 8).

## Consequences

- `DictationMode` gains `style`; `DictationOutcome` gains `.review`;
  `DictationIssue` gains `.reviewRewrite`; `DictationProcessing` gains
  `regenerate`.
- A rewrite adds roughly the model's latency (≈ 0.6 s measured) before the text
  appears, always followed by a click.

## Addition: grammar correction (E12-S3, 2026-11-09)

`StyleOptions.correctsGrammar` (off by default, so saved modes are unchanged) asks the same
on-device model to fix grammar, spelling, and punctuation and keep the speaker's words. It uses this
ADR's whole path: a fixed instruction, `PreservationChecker`, and a review with the original one tap
away. The built-in **Proper English** mode turns it on and fixes the language to English, so it needs
no network and works under the English-only scope (ADR 0029).

## Addition: choosing a tone on the review screen (E12-S5, 2026-11-17)

On iPhone and iPad the review screen offers Neutral, Casual, and Professional for **English text
only** — a dictation in English or a translation to English. `DictationProcessing.restyle` rewrites
the words before any rewrite with the mode's style and the chosen tone, through this ADR's path (fixed
instruction, `PreservationChecker`, a review with the original one tap away). It never recognises the
audio again and never sends text anywhere. The mode's own tone shows the first result without the
model; Cancel or a failure goes back to the review. The review keeps its kind, so a translation keeps
*Translate Again*. Telugu and mixed text get no tone choices: Apple's on-device model does not support
them, and a cloud model would need text to leave the device, which ADR 0031 does not allow.

## Addition: Original, Casual, and Formal (issue #189, 2026-12-12)

This replaces the three tones of E12-S5 on iPhone and iPad. The Mac is unchanged.

- **`ToneChoice`** (Domain): *Original* is the words in the language that was spoken, never rewritten or
  translated. *Casual* and *Formal* are English, rewritten on the device. Formal is stored as
  `Tone.professional`, so saved modes need no migration. Neutral and Friendly are no longer offered; a saved
  Friendly mode runs as Casual.
- **Default tone** (`AppPreferences.defaultTone`) applies to modes with no style of their own. `HandheldMode`
  (pure) combines it with the mode when recording starts, and only where `RecordingCoordinator(offersToneChoices:)` is
  on. Exact Dictation always starts on Original. Modes with a style of their own (Proper English, an email mode)
  keep it.
- **New installs** start in Clean Writing with Formal (`startHandheldInstall`). After an update the default tone is
  unset, every mode works as before, and Settings shows *Not set* until the user chooses.
- **The review** (`RecordingCoordinator+Review`) shows the choice that the text on screen belongs to. A plain
  translation, or a rewrite that keeps the speaker's tone, is none of them. A rewrite that did not apply shows as
  Original with the reason.
- **Between languages** (`RecordingCoordinator+SpokenLanguage`) the recording is recognised again, after asking when
  that uploads it. `DictationSession.styleOverride` carries the choice, also for Exact Dictation, because the user asked
  for it. Once both texts exist they are kept in memory and the recording is deleted.
- **Without Apple Intelligence** Casual and Formal are disabled and Original still works. A Formal default gives the
  English words and the reason. Sending text to a cloud model is a separate decision (issue #196).
