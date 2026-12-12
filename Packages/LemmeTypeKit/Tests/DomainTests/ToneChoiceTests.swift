import Domain
import Foundation
import TestSupport
import Testing

/// Issue #189: how Original, Casual, and Formal combine with a mode on iPhone and iPad.
struct ToneChoiceTests {
    private func resolve(
        _ mode: DictationMode, _ tone: ToneChoice?, language: String = "en-US", output: SpeechOutput = .original
    ) -> HandheldMode {
        HandheldMode(mode, defaultTone: tone, language: language, preferredOutput: output)
    }

    @Test func thereAreThreeChoicesAndFormalKeepsTheStoredProfessionalValue() {
        #expect(ToneChoice.allCases == [.original, .casual, .formal])
        #expect(ToneChoice.formal.rawValue == Tone.professional.rawValue)
        #expect(ToneChoice.allCases.map(\.tone) == [nil, .casual, .professional])
    }

    // MARK: Saved modes

    /// The mapping of every saved tone: Professional → Formal, Friendly → Casual, Neutral → Original.
    @Test(arguments: [
        (Tone.professional, ToneChoice?.some(.formal)), (.friendly, .casual), (.casual, .casual), (.neutral, nil),
    ])
    func aRewriteInASavedToneIsShownAs(tone: Tone, choice: ToneChoice?) {
        #expect(ToneChoice(rewrittenIn: tone) == choice)
    }

    @Test func aSavedFriendlyModeRunsAsCasualAndKeepsItsOtherOptions() {
        let friendly = DictationMode(name: "Chat", style: StyleOptions(tone: .friendly, length: .concise))
        for tone in [nil, ToneChoice.formal] {
            #expect(resolve(friendly, tone).mode.style == StyleOptions(tone: .casual, length: .concise))
        }
    }

    @Test func aSavedProfessionalModeIsUnchanged() {
        let professional = DictationMode(name: "Work", style: StyleOptions(tone: .professional))
        #expect(resolve(professional, .casual).mode == professional, "a mode's own tone wins over the default")
    }

    @Test func aPlainNeutralModeIsOriginalUntilADefaultToneIsChosen() {
        let plain = DictationMode(name: "Notes")
        #expect(resolve(plain, nil).mode == plain)
        #expect(resolve(plain, .original).mode == plain)
        #expect(resolve(plain, .formal).mode.style == StyleOptions(tone: .professional))
    }

    @Test(arguments: [nil, ToneChoice.original, .casual, .formal])
    func modesWithAnotherStyleOptionWorkAsBefore(tone: ToneChoice?) {
        let email = DictationMode(name: "Email", style: StyleOptions(format: .email))
        #expect(resolve(email, tone).mode == email)
        #expect(resolve(.properEnglish, tone).mode == .properEnglish, "Proper English still corrects grammar")
    }

    @Test(arguments: [nil, ToneChoice.original, .casual, .formal])
    func exactDictationIsNeverRewritten(tone: ToneChoice?) {
        #expect(resolve(.exact, tone).mode.effectiveStyle.isNone)
        #expect(resolve(.exact, tone, language: "te").speechOutput == .original)
    }

    // MARK: Output

    @Test func theCloudModeKeepsGivingEnglishUntilADefaultToneIsChosen() {
        let auto = SpokenLanguages.automatic
        let cloud = DictationMode.cloudAnyLanguageToEnglish
        #expect(resolve(cloud, nil, language: auto) == resolve(cloud, nil, language: auto, output: .english))
        #expect(resolve(cloud, nil, language: auto).speechOutput == .english)
        #expect(resolve(cloud, nil, language: auto).mode == cloud)
        #expect(resolve(cloud, .original, language: auto).speechOutput == .original)
        #expect(resolve(cloud, .formal, language: auto).speechOutput == .english)
        #expect(resolve(cloud, .formal, language: auto).mode.style.tone == .professional)
    }

    @Test func casualAndFormalAreEnglishAndOriginalIsTheSpokenLanguage() {
        #expect(resolve(.clean, .casual, language: "te").speechOutput == .english)
        #expect(resolve(.clean, .original, language: "te", output: .english).speechOutput == .original)
        #expect(resolve(.clean, .formal, language: "en-US").speechOutput == .original, "nothing to translate")
    }

    @Test func aCustomModesOwnOutputStays() {
        let telugu = DictationMode(name: "Telugu", language: "te", speechOutput: .original)
        let resolved = resolve(telugu, .formal, language: "te")
        #expect(resolved.speechOutput == .original)
        #expect(resolved.mode.style.isNone, "only English is rewritten")
        let english = DictationMode(name: "To English", language: "te", speechOutput: .english)
        #expect(resolve(english, .original, language: "te").speechOutput == .english)
    }

    // MARK: First launch

    @Test func aFreshInstallStartsInCleanWritingWithAFormalTone() {
        let preferences = FakePreferences()
        preferences.startHandheldInstall(isFresh: true)
        #expect(preferences.dictationMode == .clean && preferences.writingMode == .clean)
        #expect(preferences.defaultTone == .formal)
    }

    @Test func anUpdateKeepsItsModeAndOutput() {
        let preferences = FakePreferences(writingMode: .exact)
        preferences.startHandheldInstall(isFresh: false)
        #expect(preferences.dictationMode == .exact)
        #expect(preferences.defaultTone == nil)
    }

    /// The app can be opened again before the setup guide is finished.
    @Test func aChoiceMadeBeforeSetupEndedIsKept() {
        let preferences = FakePreferences()
        preferences.startHandheldInstall(isFresh: true)
        preferences.defaultTone = .casual
        preferences.dictationMode = .exact
        preferences.startHandheldInstall(isFresh: true)
        #expect(preferences.defaultTone == .casual && preferences.dictationMode == .exact)
    }
}

/// Issue #189: what the pipeline rewrites, and when it keeps the recording.
struct ToneChoicePipelineTests {
    private let telugu = "నేను office కి వస్తున్నాను"

    private func session(
        _ mode: DictationMode = .clean, language: String = "te", output: SpeechOutput = .original,
        override: StyleOptions? = nil
    ) throws -> DictationSession {
        var session = try TranscriptionPipelineTests.makeSession()
        session = DictationSession(
            audio: session.audio, target: nil, mode: mode.writingMode, dictationMode: mode, language: language,
            speechOutput: output)
        session.styleOverride = override
        return session
    }

    private func pipeline(_ text: String, rewriter: FakeTextRewriter, detected: String? = nil)
        -> TranscriptionPipeline
    {
        TranscriptionPipeline(
            engines: [
                FakeRecognitionEngine(
                    id: .whisper, script: .init(text: text, detectedLanguage: detected),
                    supportedLanguages: ["en", "te"], capabilities: [.languageDetection],
                    tasks: [.transcribe, .translateToEnglish])
            ], delivery: FakeTextDelivery(), rewriter: rewriter, reviewsEveryResult: true)
    }

    @Test func originalNeverCallsTheModelAndKeepsEachScriptAndTheRecording() async throws {
        let rewriter = FakeTextRewriter()
        let session = try session()
        defer { session.discardAudio() }
        let outcome = await pipeline(telugu, rewriter: rewriter).process(session) { _ in }

        #expect(
            outcome
                == .needsAttention(
                    .reviewSpokenText(language: "te"), engine: .whisper, alternatives: [], transcript: telugu))
        #expect(rewriter.rewriteCount == 0)
        #expect(TranscriptionPipelineTests.exists(session), "English can only be made from the recording")
    }

    @Test func detectedEnglishIsPlainTextAndItsRecordingIsDeleted() async throws {
        let session = try session(language: SpokenLanguages.automatic)
        let outcome = await pipeline("Send it.", rewriter: FakeTextRewriter(), detected: "en").process(session) { _ in }
        #expect(
            outcome == .needsAttention(.reviewText, engine: .whisper, alternatives: [], transcript: "Send it."))
        #expect(!TranscriptionPipelineTests.exists(session))
    }

    @Test func aStyleChosenOnTheReviewScreenRunsEvenInExactDictation() async throws {
        let rewriter = FakeTextRewriter(script: .text("Kindly send it."))
        let formal = StyleOptions(tone: .professional)
        let session = try session(.exact, output: .english, override: formal)
        defer { session.discardAudio() }
        let outcome = await pipeline("send it", rewriter: rewriter).process(session) { _ in }

        guard case .review(let review, _) = outcome else {
            Issue.record("expected a review, got \(outcome)")
            return
        }
        #expect(review.text == "Kindly send it." && review.original == "send it")
        #expect(review.style == formal && review.isTranslation && review.language == "en")
    }

    @Test func anOverrideOfNoneStopsTheModesStyle() async throws {
        let rewriter = FakeTextRewriter()
        let work = DictationMode(name: "Work", style: StyleOptions(tone: .professional))
        let session = try session(work, override: StyleOptions.none)
        defer { session.discardAudio() }
        _ = await pipeline(telugu, rewriter: rewriter).process(session) { _ in }
        #expect(rewriter.rewriteCount == 0)
    }

    @Test func englishSpeechInAToneIsNotATranslation() async throws {
        let session = try session(
            DictationMode(name: "Work", style: StyleOptions(tone: .professional)), language: "en-US")
        defer { session.discardAudio() }
        let outcome = await pipeline("send it", rewriter: FakeTextRewriter(script: .text("Kindly send it.")))
            .process(session) { _ in }
        guard case .review(let review, _) = outcome else {
            Issue.record("expected a review, got \(outcome)")
            return
        }
        #expect(!review.isTranslation)
    }

    @Test func theSpokenTextReviewHasASafeNameAndOffersCopyAndDiscard() {
        let issue = DictationIssue.reviewSpokenText(language: "te")
        #expect(issue.identifier == "review.spoken-text")
        #expect(DiagnosticValue.isSafeIdentifier(issue.identifier))
        #expect(issue.actions(alternatives: []) == [.copyText, .discard])
    }
}
