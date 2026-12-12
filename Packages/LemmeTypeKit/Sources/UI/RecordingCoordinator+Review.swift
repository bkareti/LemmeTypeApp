import Domain
import Foundation

/// One state of a review: the text shown and the choices for it (E12-S5). In memory
/// only; never logged.
struct ReviewSnapshot {
    let issue: DictationIssue
    let transcript: String?
    let review: DictationReview?
    let actions: [DictationAction]

    /// The words before any rewrite: what a newly chosen tone is applied to.
    var wordsBeforeRewrite: String? { review?.original ?? transcript }

    /// English made from speech in another language, rewritten or not (#189).
    var isTranslation: Bool { issue == .reviewTranslation || review?.isTranslation == true }
}

/// A change to the review that is being processed, and what to show again if it does
/// not finish (E12-S5).
enum ReviewChange {
    /// `replacesFirst`: a Regenerate of the first result, whose result becomes the first one.
    case tone(previous: ReviewSnapshot, replacesFirst: Bool)
    /// The same recording, recognised again in the language that was spoken (E12-S6).
    case spokenLanguage(translation: ReviewLanguageState)
    /// The same recording, recognised again as English in a chosen tone (#189).
    case english(spoken: ReviewLanguageState)
}

extension DictationIssue {
    /// A finished result waiting to be read, rather than a problem.
    var isReviewOfText: Bool {
        switch self {
        case .reviewText, .reviewSpokenText, .reviewTranslation, .reviewRewrite: true
        default: false
        }
    }

    var isRewriteReview: Bool {
        if case .reviewRewrite = self { return true }
        return false
    }
}

/// Changing the review after the result is in (E12-S5, #189): the words as spoken, or
/// English rewritten in a tone, on the device, from the words before any rewrite.
extension RecordingCoordinator {
    /// The text from before the rewrite, while a rewrite is reviewed (E10-S4).
    public var reviewOriginal: String? {
        guard attention?.isReviewOfText == true, pendingReview?.isRewritten == true else { return nil }
        return pendingReview?.original
    }

    /// Switches the review between the rewrite and the text it came from.
    public func toggleReviewOriginal() {
        guard reviewOriginal != nil else { return }
        reviewShowsOriginal.toggle()
    }

    /// The tone, format, and length of the rewrite under review (E10-S4).
    public var reviewStyle: StyleOptions? {
        attention?.isReviewOfText == true ? pendingReview?.style : nil
    }

    /// A new result arrived: nothing from an earlier rewrite belongs to it.
    func forgetRewriteIfNewResult(_ issue: DictationIssue) {
        guard issue.isReviewOfText else { return }
        pendingReview = nil
        reviewShowsOriginal = false
    }

    /// The language of the text under review: English after a translation.
    public var reviewLanguage: String? {
        guard let attention, attention.isReviewOfText, let session else { return nil }
        if let pendingReview { return pendingReview.language }
        if case .reviewSpokenText(let language) = attention { return language }
        if attention == .reviewTranslation || session.speechOutput == .english {
            return SpokenLanguages.english.code
        }
        // The pipeline names any other language, so detected speech without a name is English.
        return SpokenLanguages.isAutomatic(session.language) ? SpokenLanguages.english.code : session.language
    }

    /// Why the text under review is not the rewrite that was asked for, if it isn't.
    public var reviewNotice: RewriteNotice? {
        attention?.isReviewOfText == true ? pendingReview?.notice : nil
    }

    /// The choice the text on screen belongs to. `nil` for text that is none of them: a plain
    /// English translation, or a rewrite that kept the speaker's tone (Proper English).
    public var reviewChoice: ToneChoice? {
        guard attention?.isReviewOfText == true else { return nil }
        if let pendingReview, pendingReview.isRewritten {
            return ToneChoice(rewrittenIn: pendingReview.style.tone)
        }
        return showsTranslation ? nil : .original
    }

    /// Whether the review can show Original, Casual, and Formal: any dictation under review.
    public var canChooseReviewTone: Bool { reviewFirst != nil && session?.purpose == .dictation }

    /// Whether `choice` can be shown: from the words in memory, or from the kept recording.
    public func canChoose(_ choice: ToneChoice) -> Bool {
        guard canChooseReviewTone, reviewChange == nil else { return false }
        if choice == reviewChoice { return true }
        guard choice != .original else { return !showsTranslation || canShowSpokenLanguage }
        return isReviewInEnglish || canShowEnglishTranslation || hasRecording
    }

    /// Whether showing `choice` sends the recording to the cloud again.
    public func needsUpload(for choice: ToneChoice) -> Bool {
        guard choice != reviewChoice, session?.engine?.isCloud == true else { return false }
        if choice == .original { return showsTranslation && reviewLanguages.spoken == nil }
        return !isReviewInEnglish && !canShowEnglishTranslation
    }

    /// Shows the reviewed dictation as `choice`. What was already made is shown again without
    /// the model or the recording.
    public func changeReviewTone(_ choice: ToneChoice) {
        enqueue { $0.applyReviewChoice(choice) }
    }

    /// English made from another language is on screen.
    var showsTranslation: Bool { reviewFirst?.isTranslation == true && !reviewLanguages.showsSpoken }

    private var isReviewInEnglish: Bool { reviewLanguage.map(SpokenLanguages.isEnglish) ?? false }

    /// Called whenever processing ends in a review; only the first result is kept.
    func rememberFirstReview() {
        guard reviewFirst == nil, let attention, attention.isReviewOfText else { return }
        reviewFirst = snapshotOfReview(attention)
    }

    func forgetReviewHistory() {
        reviewFirst = nil
        reviewChange = nil
        forgetReviewLanguages()
    }

    func snapshotOfReview(_ issue: DictationIssue) -> ReviewSnapshot {
        ReviewSnapshot(issue: issue, transcript: pendingTranscript, review: pendingReview, actions: attentionActions)
    }

    private func applyReviewChoice(_ choice: ToneChoice) {
        guard canChoose(choice), choice != reviewChoice else { return }
        guard let tone = choice.tone else {
            if showsTranslation { switchToSpokenLanguage() } else { showWordsBeforeRewrite() }
            return
        }
        if canShowEnglishTranslation {
            switchToEnglishTranslation()
            if choice == reviewChoice { return }
        }
        if isReviewInEnglish { rewriteReview(in: tone) } else { requestEnglish(in: tone) }
    }

    /// Original, for English speech: the words are in memory, so nothing runs.
    private func showWordsBeforeRewrite() {
        guard let first = reviewFirst, let attention else { return }
        show(
            ReviewSnapshot(
                issue: .reviewText, transcript: first.wordsBeforeRewrite, review: nil,
                actions: actions(for: .reviewText, snapshotOfReview(attention))))
    }

    private func rewriteReview(in tone: Tone) {
        guard let first = reviewFirst, let session, let attention, let words = first.wordsBeforeRewrite,
            let language = reviewLanguage
        else { return }
        var style = session.style
        style.tone = tone
        if let made = first.review, made.isRewritten, made.style == style {
            show(first)
            return
        }
        let previous = snapshotOfReview(attention)
        guard machine.handle(.retry) else { return }
        reviewChange = .tone(previous: previous, replacesFirst: false)
        beginRetry()
        run(session) { [style] processor, updates in
            await processor.restyle(words, style: style, language: language, for: session) { updates.yield($0) }
        }
    }

    /// Rewrites the reviewed text again (Regenerate, E10-S4): in the mode's style, or
    /// in the tone the user chose on the review screen (E12-S5).
    func regenerateReview(for session: DictationSession) {
        guard let review = pendingReview, let attention, let language = reviewLanguage else { return }
        let previous = snapshotOfReview(attention)
        let isFirst = review == reviewFirst?.review
        guard machine.handle(.retry) else { return }
        reviewChange = .tone(previous: previous, replacesFirst: isFirst)
        beginRetry()
        if isFirst {
            startRegeneration(review.original, for: session)
        } else {
            run(session) { processor, updates in
                await processor.restyle(review.original, style: review.style, language: language, for: session) {
                    updates.yield($0)
                }
            }
        }
    }

    /// Ends a review change that was processed. Returns whether `outcome` belonged to one.
    func finishReviewChange(_ outcome: DictationOutcome) -> Bool {
        guard let change = reviewChange else { return false }
        reviewChange = nil
        switch change {
        case .tone(let previous, let replacesFirst):
            guard case .review(let result, _) = outcome, let first = reviewFirst else {
                show(previous)
                finishSession(displayFor: attentionDisplay)
                return true
            }
            let review = result.marked(asTranslation: first.isTranslation)
            // A translation stays a translation (Translate Again is kept); a rewrite review stays one.
            let issue = first.issue.isRewriteReview ? DictationIssue.reviewRewrite(review.notice) : first.issue
            let shown = ReviewSnapshot(
                issue: issue, transcript: review.text, review: review, actions: actions(for: issue, previous))
            show(shown)
            if replacesFirst { reviewFirst = shown }
            feedback.announce(
                String(localized: "Dictation needs your attention. \(issue.userMessage)", bundle: .module))
            finishSession(displayFor: attentionDisplay)
        case .spokenLanguage(let translation):
            finishSpokenLanguage(outcome, translation: translation)
        case .english(let spoken):
            finishEnglish(outcome, spoken: spoken)
        }
        return true
    }

    /// Cancel while a review change runs goes back to the review instead of ending the
    /// session. Returns whether it did.
    func cancelReviewChange() -> Bool {
        guard reviewChange != nil, machine.state == .processing else { return false }
        stopProcessing()
        _ = finishReviewChange(.cancelled)
        return true
    }

    private func actions(for issue: DictationIssue, _ previous: ReviewSnapshot) -> [DictationAction] {
        if issue == previous.issue { return previous.actions }
        if let first = reviewFirst, issue == first.issue { return first.actions }
        return issue.actions(alternatives: []).filter(isOffered)
    }

    /// Puts `snapshot` on screen, moving the recorder to its issue.
    func show(_ snapshot: ReviewSnapshot) {
        switch machine.state {
        case .needsAttention(let current) where current == snapshot.issue:
            break
        case .needsAttention:
            guard machine.handle(.retry), machine.handle(.processingNeedsAttention(snapshot.issue)) else { return }
        default:
            guard machine.handle(.processingNeedsAttention(snapshot.issue)) else { return }
        }
        pendingTranscript = snapshot.transcript
        pendingReview = snapshot.review
        reviewShowsOriginal = false
        attentionActions = snapshot.actions
        sync()
    }
}

extension DictationReview {
    /// A rewrite of a translation is still one: only the pipeline's first result knows it.
    fileprivate func marked(asTranslation isTranslation: Bool) -> DictationReview {
        DictationReview(
            text: text, original: original, language: language, style: style, notice: notice,
            isTranslation: isTranslation)
    }
}
