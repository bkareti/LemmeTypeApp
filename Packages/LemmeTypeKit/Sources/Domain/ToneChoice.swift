/// The three ways iPhone and iPad offer a dictation (issue #189,
/// docs/decisions/0024-tone-and-style-rewriting.md). Raw values are stable.
public enum ToneChoice: String, CaseIterable, Codable, Sendable {
    /// The words in the language that was spoken, each in its own script. Never rewritten or translated.
    case original
    /// English in a relaxed tone.
    case casual
    /// English in a professional tone; stored under the raw value of ``Tone/professional``.
    case formal = "professional"

    /// The choice that a rewrite in `tone` is shown as; `nil` for a rewrite that keeps the speaker's tone.
    public init?(rewrittenIn tone: Tone) {
        switch tone {
        case .neutral: return nil
        case .casual, .friendly: self = .casual
        case .professional: self = .formal
        }
    }

    /// The tone to rewrite in; `nil` for ``original``, which is never rewritten.
    public var tone: Tone? {
        switch self {
        case .original: nil
        case .casual: .casual
        case .formal: .professional
        }
    }
}

/// What an iPhone or iPad session runs: the mode with its tone settled, and the text it produces.
public struct HandheldMode: Equatable, Sendable {
    public let mode: DictationMode
    public let speechOutput: SpeechOutput

    /// - Parameters:
    ///   - mode: the mode the session resolved to, as it was saved.
    ///   - defaultTone: Settings › Default tone. `nil` (an app updated from a version without the
    ///     setting) keeps what every mode did before.
    ///   - language: the language that will be spoken, or ``SpokenLanguages/automatic``.
    ///   - preferredOutput: Settings › Text you get, for a mode that names no output.
    public init(
        _ mode: DictationMode, defaultTone: ToneChoice?, language: String, preferredOutput: SpeechOutput
    ) {
        var resolved = mode
        // Friendly is not offered on these devices; a saved one is Casual.
        if resolved.style.tone == .friendly { resolved.style.tone = .casual }
        var output = mode.speechOutput ?? preferredOutput
        // A mode with a style of its own (Proper English, an email mode) keeps it.
        if let defaultTone, mode.effectiveStyle.isNone {
            // Exact Dictation never rewrites, so it always starts on Original.
            let tone = mode.writingMode == .exact ? nil : defaultTone.tone
            // The ready-made Cloud mode writes English only because that was once its purpose; a
            // custom mode's output is the user's own choice and stays.
            let chosenOutput = mode.id == .cloudAnyLanguageToEnglish ? nil : mode.speechOutput
            if let tone, SpokenLanguages.isEnglish(language) || chosenOutput != .original {
                resolved.style.tone = tone
                // Casual and Formal are English; English speech needs no translation.
                if !SpokenLanguages.isEnglish(language) { output = .english }
            } else {
                output = chosenOutput ?? .original
            }
        }
        self.mode = resolved
        speechOutput = output
    }
}

extension AppPreferences {
    /// Gives a new iPhone or iPad install Clean Writing in a Formal tone. An app that was already used
    /// keeps its mode and output, and so does one where a tone was chosen.
    public func startHandheldInstall(isFresh: Bool) {
        guard isFresh, defaultTone == nil else { return }
        writingMode = .clean
        dictationMode = .clean
        defaultTone = .formal
    }
}
