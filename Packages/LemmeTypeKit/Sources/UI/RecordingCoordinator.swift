import Domain
import Foundation
import Observation
import Support

/// Runs dictation sessions: turns shortcut, menu, and overlay commands into
/// recorder transitions, capture calls, and processing, one at a time and in
/// order. The overlay and menu observe ``state``.
///
/// Each finished recording becomes one ``DictationSession`` that this
/// coordinator owns until it is delivered, cancelled, or discarded; results
/// from any other session are ignored (see `RecordingCoordinator+Processing`).
@MainActor
@Observable
// swiftlint:disable:next type_body_length
public final class RecordingCoordinator {
    public enum RecoveryAction: Equatable, Sendable {
        case openPermissions
        case openAudioSettings
        case tryAgain
    }

    public internal(set) var state: RecorderState = .idle
    /// Current meter value while recording; 0 otherwise.
    public private(set) var level: Float = 0
    public private(set) var recordingStartedAt: Date?
    /// What processing is doing, while ``state`` is `.processing`.
    public internal(set) var processingPhase: ProcessingPhase?
    /// Recognition progress (0...1) when the engine reports it.
    public internal(set) var processingProgress: Double?
    /// How the last completed session's text was delivered.
    public internal(set) var lastDelivery: DeliveryMethod?
    /// Choices for the current ``attention`` issue.
    public internal(set) var attentionActions: [DictationAction] = []
    /// The mode the next session will use, shown before and during recording.
    /// Stored in preferences (Settings may also change it there).
    public var writingMode: WritingMode {
        didSet { preferences.writingMode = writingMode }
    }
    /// Mode, language, engine choice, and personalization captured when the
    /// current recording started (see `RecordingCoordinator+Settings`).
    var activeSettings: SessionSettings?
    /// What the current session's speech is for (dictation or a voice edit).
    public private(set) var activePurpose: SessionPurpose?
    /// Context captured (or refused) when the current session started; shown
    /// in the overlay. Never contains text the UI displays.
    public private(set) var activeContext: ContextCapture?

    /// Called when a session ends for any reason, so the shortcut can re-arm.
    public var onSessionEnded: @MainActor () -> Void = {}
    /// Opens a settings pane for a recovery action.
    public var onOpenSettings: @MainActor (SettingsNavigation.Pane) -> Void = { _ in }
    /// Saves a copy of a kept recording where the user chooses (Save Audio…).
    public var onSaveAudio: @MainActor (URL) async -> Void = { _ in }
    /// Shows the subscription offer: called when a start is refused for want of a subscription, and by the
    /// "See Subscription" choice (E13-S5).
    public var onOpenSubscription: @MainActor () -> Void = {}

    var machine = RecorderStateMachine()
    public let capture: any AudioCapturing
    let processor: any DictationProcessing
    let feedback: any RecordingFeedback
    let preferences: any AppPreferences
    /// Whether Original, Casual, and Formal apply (#189): iPhone and iPad only.
    let offersToneChoices: Bool
    /// Asked before every start; `nil` where the app is not sold by subscription (the Mac app).
    let entitlement: (any EntitlementChecking)?
    let speechAuthorizer: (any SpeechRecognitionAuthorizing)?
    let textCopier: (any TextCopying)?
    /// Records text the user copies from a review or an issue (E6-S3).
    let history: any DictationHistoryRecording
    let finishedDisplay: Duration
    let failureDisplay: Duration
    let attentionDisplay: Duration
    let diagnostics: any DiagnosticsRecording
    /// How long a recording may run (E8-S4); none on the Mac.
    public let limits: RecordingLimits
    /// The clock the time limit runs on; a test drives it by hand.
    let limitClock: any Clock<Duration>
    var limitTask: Task<Void, Never>?
    /// The personalization library to capture when a recording starts (E4-S2).
    let personalization: @MainActor () -> PersonalizationLibrary
    /// Loads and unloads models around sessions (E5-S4); see `RecordingCoordinator+Residency`.
    let residency: (any ModelResidencyManaging)?
    var residencyQueue: Task<Void, Never>?

    var queue: Task<Void, Never>?
    var processingTask: Task<Void, Never>?
    var updatesTask: Task<Void, Never>?
    private var eventsTask: Task<Void, Never>?
    private var dismissTask: Task<Void, Never>?
    private var target: ActivationTarget?
    /// The session being processed or waiting for a decision.
    var session: DictationSession?
    /// Text kept in memory for Copy / Retry Delivery; never logged.
    var pendingTranscript: String?
    /// The rewrite under review and the text it came from (E10-S4); never logged.
    var pendingReview: DictationReview?
    /// Whether the original is shown instead of the rewrite; Copy copies what is shown (E10-S4).
    public internal(set) var reviewShowsOriginal = false
    /// The first result under review, before the user chose another tone (E12-S5); never logged.
    var reviewFirst: ReviewSnapshot?
    /// The session's recording still exists, so it can be recognised in another language (#189).
    var hasRecording = false
    /// A tone change being processed, and the review to show again if it does not finish (E12-S5).
    var reviewChange: ReviewChange?
    /// The translation and the text in the spoken language, when both have been shown (E12-S6).
    var reviewLanguages = ReviewLanguages()

    public init(
        capture: any AudioCapturing,
        processor: any DictationProcessing,
        feedback: any RecordingFeedback,
        preferences: any AppPreferences,
        speechAuthorizer: (any SpeechRecognitionAuthorizing)? = nil,
        textCopier: (any TextCopying)? = nil,
        history: any DictationHistoryRecording = DiscardingHistory(),
        finishedDisplay: Duration = .seconds(1.5),
        failureDisplay: Duration = .seconds(8),
        attentionDisplay: Duration = .seconds(120),
        personalization: @escaping @MainActor () -> PersonalizationLibrary = { .empty },
        residency: (any ModelResidencyManaging)? = nil,
        diagnostics: any DiagnosticsRecording = DiscardingDiagnostics(),
        limits: RecordingLimits = .none,
        limitClock: any Clock<Duration> = ContinuousClock(),
        entitlement: (any EntitlementChecking)? = nil,
        offersToneChoices: Bool = false
    ) {
        self.offersToneChoices = offersToneChoices
        self.entitlement = entitlement
        self.limits = limits
        self.limitClock = limitClock
        self.residency = residency
        self.diagnostics = diagnostics
        self.personalization = personalization
        self.capture = capture
        self.processor = processor
        self.feedback = feedback
        self.preferences = preferences
        self.writingMode = preferences.writingMode
        self.speechAuthorizer = speechAuthorizer
        self.textCopier = textCopier
        self.history = history
        self.finishedDisplay = finishedDisplay
        self.failureDisplay = failureDisplay
        self.attentionDisplay = attentionDisplay
    }

    // MARK: Commands

    public func handle(_ command: ActivationCommand) {
        switch command {
        case .start(let target): requestStart(target: target)
        case .startEditing(let target): requestStart(target: target, purpose: .editing)
        case .stop: requestStop()
        case .cancel: requestCancel()
        }
    }

    public func requestStart(target: ActivationTarget?, purpose: SessionPurpose = .dictation) {
        enqueue { await $0.start(target: target, purpose: purpose) }
    }

    public func requestStop() {
        enqueue { await $0.stop() }
    }

    public func requestCancel() {
        enqueue { await $0.cancel() }
    }

    /// Hides a finished session's overlay. A kept recording is deleted.
    public func dismiss() {
        dismissTask?.cancel()
        if machine.handle(.reset) {
            discardSession()
            sync()
        }
    }

    public func perform(_ action: RecoveryAction) {
        dismiss()
        switch action {
        case .openPermissions: onOpenSettings(.permissions)
        case .openAudioSettings: onOpenSettings(.audio)
        case .tryAgain: requestStart(target: nil)
        }
    }

    /// Waits for every queued command and any processing. For tests and app termination.
    public func settle() async {
        while true {
            let queued = queue
            let processing = processingTask
            await queued?.value
            await processing?.value
            if queue == queued && processingTask == processing { return }
        }
    }

    // MARK: Transitions

    func enqueue(_ operation: @escaping @MainActor (RecordingCoordinator) async -> Void) {
        let previous = queue
        queue = Task { [weak self] in
            await previous?.value
            guard let self else { return }
            await operation(self)
        }
    }

    private func start(target: ActivationTarget?, purpose: SessionPurpose) async {
        guard machine.handle(.activate) else { return }
        dismissTask?.cancel()
        discardSession()  // a recording kept for a decision is replaced by the new one
        sync()
        self.target = target
        writingMode = preferences.writingMode  // Settings may have changed it
        activeSettings = currentSettings(target: target)
        activePurpose = purpose
        activeContext = target?.context
        // Without a trial or subscription nothing is recorded, from any way of starting.
        if await refusesWithoutSubscription() { return }
        // A voice edit that can't run is refused before the user speaks.
        if purpose == .editing,
            let issue = await processor.editingIssue(
                for: target, language: SpokenLanguages.editingLanguage(for: preferences.dictationLanguage))
        {
            refuse(issue)
            return
        }
        if await refusesLanguage(for: purpose) { return }
        do {
            let events = try await capture.start(input: preferences.audioInput)
            guard machine.handle(.captureStarted) else {
                await capture.cancel()
                return
            }
            recordingStartedAt = Date()
            markResidencyBusy(warmingUp: true)
            startLimitTimer()
            sync()
            feedback.play(.start)
            feedback.announce(startAnnouncement(purpose: purpose, context: target?.context))
            eventsTask = Task { [weak self] in
                for await event in events {
                    self?.receive(event)
                }
            }
        } catch {
            await fail(error)
        }
    }

    private func receive(_ event: AudioCaptureEvent) {
        switch event {
        case .level(let value) where state == .recording:
            level = value
        case .failed(let error):
            enqueue { await $0.fail(error) }
        case .level, .audio, .fellBackToSystemDefault:
            break
        }
    }

    private func stop() async {
        guard machine.handle(.stopRequested) else { return }
        cancelLimitTimer()
        level = 0
        sync()
        do {
            let recording = try await capture.stop()
            guard machine.handle(.captureFinished) else { return }
            sync()
            feedback.play(.stop)
            feedback.announce(String(localized: "Recording stopped", bundle: .module))
            let settings = activeSettings ?? currentSettings(target: target)
            let session = settings.session(audio: recording, target: target, purpose: activePurpose ?? .dictation)
            self.session = session
            hasRecording = true
            startProcessing(session)
        } catch {
            await fail(error)
        }
    }

    private func cancel() async {
        if cancelReviewChange() { return }
        guard machine.handle(.cancel) else { return }
        cancelLimitTimer()
        stopProcessing()
        await capture.cancel()
        discardSession()
        level = 0
        sync()
        feedback.announce(String(localized: "Recording cancelled", bundle: .module))
        finishSession(displayFor: finishedDisplay)
    }

    private func fail(_ error: AudioCaptureError) async {
        guard machine.handle(.fail(error)) else { return }
        cancelLimitTimer()
        stopProcessing()
        await capture.cancel()  // releases the microphone and deletes partial audio
        discardSession()
        level = 0
        sync()
        feedback.announce(String(localized: "Recording failed. \(error.userMessage)", bundle: .module))
        Log.audio.error("Session failed: \(error.identifier, privacy: .public)")
        finishSession(displayFor: failureDisplay)
    }

    /// Ends the visible session. A session waiting for a decision keeps its
    /// recording until it is dismissed.
    func finishSession(displayFor duration: Duration) {
        markResidencyIdle()
        target = nil
        activeSettings = nil
        activePurpose = nil
        activeContext = nil
        recordingStartedAt = nil
        eventsTask?.cancel()
        eventsTask = nil
        onSessionEnded()
        dismissTask?.cancel()
        dismissTask = Task { [weak self] in
            try? await Task.sleep(for: duration)
            guard !Task.isCancelled else { return }
            self?.dismiss()
        }
    }

    func cancelPendingDismiss() {
        dismissTask?.cancel()
    }

    func sync() {
        guard state != machine.state else { return }
        state = machine.state
        diagnostics.record(.recorder, "recorder.state", ["state": .id(Self.diagnosticName(for: state))])
    }

    static func diagnosticName(for state: RecorderState) -> String {
        switch state {
        case .idle: "idle"
        case .preparing: "preparing"
        case .recording: "recording"
        case .stopping: "stopping"
        case .processing: "processing"
        case .completed: "completed"
        case .cancelled: "cancelled"
        case .failed(let error): "failed.\(error.identifier)"
        case .needsAttention(let issue): "needs-attention.\(issue.identifier)"
        }
    }
}

extension RecordingCoordinator {
    public var failure: AudioCaptureError? {
        if case .failed(let error) = state { return error }
        return nil
    }

    /// The processing issue waiting for the user's decision, if any.
    public var attention: DictationIssue? {
        if case .needsAttention(let issue) = state { return issue }
        return nil
    }

    /// The translation waiting to be inserted or copied, while it is reviewed
    /// (E9-S5). In memory only; cleared with the session.
    public var reviewText: String? {
        switch attention {
        case .reviewTranslation, .reviewRewrite, .reviewText, .reviewSpokenText: pendingTranscript
        default: nil
        }
    }

    /// Recording, processing, or holding a recording for a decision.
    public var hasActiveSession: Bool {
        state.isCapturing || state == .processing || attention != nil
    }

    public var recoveryAction: RecoveryAction? {
        switch failure {
        case .microphonePermissionMissing: .openPermissions
        case .noInputDevice, .deviceDisconnected: .openAudioSettings
        case .interrupted, .engineFailure, .storageFailure, .alreadyCapturing, .notCapturing: .tryAgain
        case .insufficientStorage: nil
        case nil: nil
        }
    }
}
