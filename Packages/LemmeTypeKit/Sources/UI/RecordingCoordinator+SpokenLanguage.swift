import Domain
import Foundation

/// A review in one language: what is shown, the first result, and the style it was asked in (E12-S6).
struct ReviewLanguageState {
    var snapshot: ReviewSnapshot
    let first: ReviewSnapshot?
    let styleOverride: StyleOptions?
}

/// The English text and the text in the spoken language, once each has been shown, so
/// switching back needs no new upload (E12-S6, #189). In memory only; never logged.
struct ReviewLanguages {
    var translation: ReviewLanguageState?
    var spoken: ReviewLanguageState?
    var showsSpoken = false
    /// Why the last attempt to get the text in the other language failed.
    var failure: DictationIssue?
}

/// Switching a review between English and the language that was spoken (E12-S6, #189): the same
/// recording is recognised again, for example as Telugu with English words kept in English
/// (Sarvam `codemix` behind the gateway). Once both texts exist the recording is deleted.
extension RecordingCoordinator {
    /// The spoken language of the translation under review, or `nil` when it was detected.
    public var reviewSpokenLanguage: String? {
        guard let language = session?.language, !SpokenLanguages.isAutomatic(language) else { return nil }
        return language
    }

    /// A translation is under review and its spoken-language text can be shown: already
    /// fetched, or the recording is still kept.
    public var canShowSpokenLanguage: Bool {
        guard attention?.isReviewOfText == true, showsTranslation, reviewChange == nil,
            session?.purpose == .dictation
        else { return false }
        return reviewLanguages.spoken != nil || hasRecording
    }

    /// The spoken-language text is shown and the English text is one tap away.
    public var canShowEnglishTranslation: Bool {
        reviewLanguages.showsSpoken && reviewLanguages.translation != nil && reviewChange == nil
    }

    /// The English text is a plain translation: none of the tone choices leads back to it.
    public var isEnglishWithoutToneChoice: Bool {
        guard canShowEnglishTranslation, let english = reviewLanguages.translation?.snapshot else { return false }
        guard let review = english.review, review.isRewritten else { return true }
        return ToneChoice(rewrittenIn: review.style.tone) == nil
    }

    /// Why the text in the other language could not be fetched, while the earlier one is shown again.
    public var reviewLanguageFailure: DictationIssue? { reviewLanguages.failure }

    public func showEnglishTranslation() {
        enqueue { $0.switchToEnglishTranslation() }
    }

    func forgetReviewLanguages() {
        reviewLanguages = ReviewLanguages()
    }

    private func currentLanguageState() -> ReviewLanguageState? {
        guard let attention else { return nil }
        return ReviewLanguageState(
            snapshot: snapshotOfReview(attention), first: reviewFirst, styleOverride: session?.styleOverride)
    }

    private func restore(_ state: ReviewLanguageState, output: SpeechOutput) {
        session?.speechOutput = output
        session?.styleOverride = state.styleOverride
        show(state.snapshot)
        reviewFirst = state.first
    }

    func switchToSpokenLanguage() {
        guard canShowSpokenLanguage, var next = session, let translation = currentLanguageState() else { return }
        reviewLanguages.failure = nil
        reviewLanguages.translation = translation
        if let spoken = reviewLanguages.spoken {
            reviewLanguages.showsSpoken = true
            restore(spoken, output: .original)
            return
        }
        guard machine.handle(.retry) else { return }
        reviewChange = .spokenLanguage(translation: translation)
        beginRetry()
        next.speechOutput = .original
        next.styleOverride = StyleOptions.none  // Original is never rewritten, whatever the mode says
        session = next
        startProcessing(next)
    }

    func switchToEnglishTranslation() {
        guard canShowEnglishTranslation, let english = reviewLanguages.translation else { return }
        reviewLanguages.spoken = currentLanguageState()
        reviewLanguages.showsSpoken = false
        restore(english, output: .english)
    }

    /// Recognises the kept recording again as English in `tone`, when the review began in
    /// another language (#189).
    func requestEnglish(in tone: Tone) {
        guard hasRecording, var next = session, let spoken = currentLanguageState() else { return }
        guard machine.handle(.retry) else { return }
        reviewLanguages.failure = nil
        reviewChange = .english(spoken: spoken)
        beginRetry()
        var style = next.style
        style.tone = tone
        next.styleOverride = style
        next.speechOutput = .english
        session = next
        startProcessing(next)
    }

    /// Ends the recognition in the spoken language: shows its text, or the translation again
    /// with the reason when it failed or was cancelled.
    func finishSpokenLanguage(_ outcome: DictationOutcome, translation: ReviewLanguageState) {
        guard case .needsAttention(let issue, _, _, let transcript?) = outcome, issue.isReviewOfText else {
            reviewLanguages.translation = nil
            returnToReview(translation, output: .english, after: outcome)
            return
        }
        var english = translation
        english.snapshot = translation.snapshot.withoutRecordingActions()
        reviewLanguages.translation = english
        reviewLanguages.showsSpoken = true
        present(
            ReviewSnapshot(
                issue: issue, transcript: transcript, review: nil,
                actions: issue.actions(alternatives: []).filter(isOffered)))
    }

    /// Ends the recognition as English: shows the rewrite, or the spoken text again with the reason.
    func finishEnglish(_ outcome: DictationOutcome, spoken: ReviewLanguageState) {
        let issue: DictationIssue
        let text: String
        var review: DictationReview?
        switch outcome {
        case .review(let rewritten, _):
            (issue, text, review) = (.reviewRewrite(rewritten.notice), rewritten.text, rewritten)
        case .needsAttention(let plain, _, _, let transcript?) where plain.isReviewOfText:
            (issue, text) = (plain, transcript)  // a snippet is never rewritten
        default:
            returnToReview(spoken, output: .original, after: outcome)
            return
        }
        reviewLanguages.spoken = spoken
        reviewLanguages.showsSpoken = false
        present(
            ReviewSnapshot(
                issue: issue, transcript: text, review: review,
                actions: issue.actions(alternatives: []).filter(isOffered)
            ).withoutRecordingActions())
    }

    private func returnToReview(
        _ state: ReviewLanguageState, output: SpeechOutput, after outcome: DictationOutcome
    ) {
        if case .needsAttention(let issue, _, _, _) = outcome { reviewLanguages.failure = issue }
        restore(state, output: output)
        finishSession(displayFor: attentionDisplay)
    }

    /// Shows the text in the other language. Both texts exist now, so the recording is deleted.
    private func present(_ snapshot: ReviewSnapshot) {
        session?.discardAudio()
        hasRecording = false
        show(snapshot)
        reviewFirst = snapshot
        feedback.announce(
            String(localized: "Dictation needs your attention. \(snapshot.issue.userMessage)", bundle: .module))
        finishSession(displayFor: attentionDisplay)
    }
}

extension ReviewSnapshot {
    /// The same review without the choices that need the recording.
    func withoutRecordingActions() -> ReviewSnapshot {
        ReviewSnapshot(
            issue: issue, transcript: transcript, review: review,
            actions: actions.filter { action in
                switch action {
                case .retry, .useEngine, .useLanguage, .saveAudio: false
                default: true
                }
            })
    }
}
