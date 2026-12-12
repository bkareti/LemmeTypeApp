import Domain

/// What a session takes from Settings when its recording starts (E2-S9,
/// E4-S5, E4-S7): the resolved mode and everything it decides. Later changes
/// in Settings only affect the next session.
struct SessionSettings: Sendable {
    let resolved: ResolvedMode
    let language: String
    let speechOutput: SpeechOutput
    let enginePreference: EnginePreference
    let personalization: PersonalizationLibrary

    /// `offersToneChoices`: an iPhone or iPad, where Original, Casual, and Formal apply (#189).
    init(
        preferences: any AppPreferences, library: PersonalizationLibrary, target: ActivationTarget?,
        offersToneChoices: Bool = false
    ) {
        let chosen = ModeResolver.resolve(
            bundleIdentifier: target?.bundleIdentifier, defaultMode: preferences.dictationMode, library: library)
        language = chosen.mode.language ?? preferences.dictationLanguage
        if offersToneChoices {
            let handheld = HandheldMode(
                chosen.mode, defaultTone: preferences.defaultTone, language: language,
                preferredOutput: preferences.speechOutput)
            resolved = ResolvedMode(mode: handheld.mode, source: chosen.source)
            speechOutput = handheld.speechOutput
        } else {
            resolved = chosen
            speechOutput = chosen.mode.speechOutput ?? preferences.speechOutput
        }
        enginePreference = EnginePreference(
            selected: resolved.mode.engine ?? preferences.selectedEngine,
            fallsBackAutomatically: preferences.fallsBackToReadyEngine)
        personalization = library
    }

    func session(audio: RecordedAudio, target: ActivationTarget?, purpose: SessionPurpose) -> DictationSession {
        DictationSession(
            audio: audio, target: target, mode: resolved.mode.writingMode, dictationMode: resolved.mode,
            modeSource: resolved.source, purpose: purpose, language: language, speechOutput: speechOutput,
            enginePreference: enginePreference,
            personalization: personalization)
    }
}

extension RecordingCoordinator {
    func currentSettings(target: ActivationTarget?) -> SessionSettings {
        SessionSettings(
            preferences: preferences, library: personalization(), target: target, offersToneChoices: offersToneChoices)
    }

    /// The current session's audio goes to the cloud (ADR 0031), so the screen says so.
    public var isUsingCloudSpeech: Bool { activeSettings?.enginePreference.selected?.isCloud == true }

    /// The writing mode captured when the current recording started; shown
    /// in the overlay and stored with the session.
    public var activeMode: WritingMode? { activeSettings?.resolved.mode.writingMode }

    /// The dictation mode resolved when the current recording started.
    public var activeDictationMode: DictationMode? { activeSettings?.resolved.mode }

    /// Whether the current mode came from the default or an app rule.
    public var activeModeSource: ModeSource? { activeSettings?.resolved.source }
}
