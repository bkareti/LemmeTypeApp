import Domain
import Foundation
import Synchronization

/// In-memory `AppPreferences`.
public final class FakePreferences: AppPreferences {
    private struct Values {
        var hasCompletedOnboarding: Bool
        var dictationShortcut: KeyboardShortcut?
        var activationMode: ActivationMode
        var audioInput: AudioInputSelection
        var playsFeedbackSounds: Bool
        var dictationLanguage: String
        var writingMode: WritingMode
        var dictationMode: DictationModeID?
        var selectedEngine: RecognitionEngineID?
        var clipboardFallback: ClipboardFallbackPolicy
        var fallsBackToReadyEngine: Bool
        var usesFormattingContext: Bool
        var allowsVoiceEditing: Bool
        var voiceEditShortcut: KeyboardShortcut?
        var contextExcludedApplications: [String]
        var speechOutput: SpeechOutput = .original
        var defaultTone: ToneChoice?
        var whisperModel: WhisperModelChoice = .automatic
        var performanceProfile: PerformanceProfile = .automatic
        var modelIdleUnload: IdleUnloadPolicy = .default
        var historyRetention: HistoryRetention = .off
        var checksForUpdatesWeekly = false
        var lastUpdateCheck: Date?
    }

    private let values: Mutex<Values>

    public init(
        hasCompletedOnboarding: Bool = false,
        dictationShortcut: KeyboardShortcut? = nil,
        activationMode: ActivationMode = .pushToTalk,
        audioInput: AudioInputSelection = .systemDefault,
        playsFeedbackSounds: Bool = false,
        dictationLanguage: String = "en-US",
        writingMode: WritingMode = .exact,
        selectedEngine: RecognitionEngineID? = nil,
        clipboardFallback: ClipboardFallbackPolicy = .default,
        fallsBackToReadyEngine: Bool = false,
        usesFormattingContext: Bool = false,
        allowsVoiceEditing: Bool = true,
        contextExcludedApplications: [String] = []
    ) {
        values = Mutex(
            Values(
                hasCompletedOnboarding: hasCompletedOnboarding,
                dictationShortcut: dictationShortcut,
                activationMode: activationMode,
                audioInput: audioInput,
                playsFeedbackSounds: playsFeedbackSounds,
                dictationLanguage: dictationLanguage,
                writingMode: writingMode,
                dictationMode: nil,
                selectedEngine: selectedEngine,
                clipboardFallback: clipboardFallback,
                fallsBackToReadyEngine: fallsBackToReadyEngine,
                usesFormattingContext: usesFormattingContext,
                allowsVoiceEditing: allowsVoiceEditing,
                voiceEditShortcut: nil,
                contextExcludedApplications: contextExcludedApplications
            ))
    }

    public var historyRetention: HistoryRetention {
        get { values.withLock { $0.historyRetention } }
        set { values.withLock { $0.historyRetention = newValue } }
    }

    public var checksForUpdatesWeekly: Bool {
        get { values.withLock { $0.checksForUpdatesWeekly } }
        set { values.withLock { $0.checksForUpdatesWeekly = newValue } }
    }

    public var lastUpdateCheck: Date? {
        get { values.withLock { $0.lastUpdateCheck } }
        set { values.withLock { $0.lastUpdateCheck = newValue } }
    }

    public var speechOutput: SpeechOutput {
        get { values.withLock { $0.speechOutput } }
        set { values.withLock { $0.speechOutput = newValue } }
    }

    public var hasCompletedOnboarding: Bool {
        get { values.withLock { $0.hasCompletedOnboarding } }
        set { values.withLock { $0.hasCompletedOnboarding = newValue } }
    }

    public var dictationShortcut: KeyboardShortcut? {
        get { values.withLock { $0.dictationShortcut } }
        set { values.withLock { $0.dictationShortcut = newValue } }
    }

    public var activationMode: ActivationMode {
        get { values.withLock { $0.activationMode } }
        set { values.withLock { $0.activationMode = newValue } }
    }

    public var audioInput: AudioInputSelection {
        get { values.withLock { $0.audioInput } }
        set { values.withLock { $0.audioInput = newValue } }
    }

    public var playsFeedbackSounds: Bool {
        get { values.withLock { $0.playsFeedbackSounds } }
        set { values.withLock { $0.playsFeedbackSounds = newValue } }
    }

    public var dictationLanguage: String {
        get { values.withLock { $0.dictationLanguage } }
        set { values.withLock { $0.dictationLanguage = newValue } }
    }

    public var writingMode: WritingMode {
        get { values.withLock { $0.writingMode } }
        set { values.withLock { $0.writingMode = newValue } }
    }

    public var dictationMode: DictationModeID {
        get { values.withLock { $0.dictationMode ?? DictationMode.builtIn(for: $0.writingMode).id } }
        set { values.withLock { $0.dictationMode = newValue } }
    }

    public var defaultTone: ToneChoice? {
        get { values.withLock { $0.defaultTone } }
        set { values.withLock { $0.defaultTone = newValue } }
    }

    public var selectedEngine: RecognitionEngineID? {
        get { values.withLock { $0.selectedEngine } }
        set { values.withLock { $0.selectedEngine = newValue } }
    }

    public var clipboardFallback: ClipboardFallbackPolicy {
        get { values.withLock { $0.clipboardFallback } }
        set { values.withLock { $0.clipboardFallback = newValue } }
    }

    public var fallsBackToReadyEngine: Bool {
        get { values.withLock { $0.fallsBackToReadyEngine } }
        set { values.withLock { $0.fallsBackToReadyEngine = newValue } }
    }

    public var usesFormattingContext: Bool {
        get { values.withLock { $0.usesFormattingContext } }
        set { values.withLock { $0.usesFormattingContext = newValue } }
    }

    public var allowsVoiceEditing: Bool {
        get { values.withLock { $0.allowsVoiceEditing } }
        set { values.withLock { $0.allowsVoiceEditing = newValue } }
    }

    public var voiceEditShortcut: KeyboardShortcut? {
        get { values.withLock { $0.voiceEditShortcut } }
        set { values.withLock { $0.voiceEditShortcut = newValue } }
    }

    public var whisperModel: WhisperModelChoice {
        get { values.withLock { $0.whisperModel } }
        set { values.withLock { $0.whisperModel = newValue } }
    }

    public var performanceProfile: PerformanceProfile {
        get { values.withLock { $0.performanceProfile } }
        set { values.withLock { $0.performanceProfile = newValue } }
    }

    public var modelIdleUnload: IdleUnloadPolicy {
        get { values.withLock { $0.modelIdleUnload } }
        set { values.withLock { $0.modelIdleUnload = newValue } }
    }

    public var contextExcludedApplications: [String] {
        get { values.withLock { $0.contextExcludedApplications } }
        set { values.withLock { $0.contextExcludedApplications = newValue } }
    }
}
