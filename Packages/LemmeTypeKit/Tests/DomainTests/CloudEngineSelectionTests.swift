import Domain
import Foundation
import TestSupport
import Testing

/// A cloud engine runs only when the user picked it (ADR 0031).
struct CloudEngineSelectionTests {
    @Test func theCloudEngineIsUsedWhenItIsPreferred() {
        #expect(
            EngineSelector.choose(preferred: .cloud, candidates: [(.whisper, .ready), (.cloud, .ready)])
                == .engine(.cloud))
    }

    @Test func automaticNeverPicksTheCloudEngine() {
        #expect(
            EngineSelector.choose(preferred: nil, candidates: [(.cloud, .ready), (.whisper, .ready)])
                == .engine(.whisper))
        #expect(EngineSelector.choose(preferred: nil, candidates: [(.cloud, .ready)]) == .noneAvailable)
    }

    @Test func fallbackNeverMovesALocalChoiceToTheCloud() {
        let choice = EngineSelector.choose(
            preferred: .whisper, fallsBackAutomatically: true,
            candidates: [(.whisper, .assetsMissing), (.cloud, .ready)])
        #expect(choice == .unavailable(.whisper, .assetsMissing, alternatives: []))
    }

    @Test func aMissingPreferredEngineNeverBecomesTheCloudEngine() {
        let removed = RecognitionEngineID(rawValue: "removed")
        #expect(EngineSelector.choose(preferred: removed, candidates: [(.cloud, .ready)]) == .noneAvailable)
    }

    @Test func theCloudEngineIsNeverOfferedAsAnAlternative() {
        let choice = EngineSelector.choose(
            preferred: .appleSpeech, candidates: [(.appleSpeech, .assetsMissing), (.cloud, .ready), (.whisper, .ready)])
        #expect(choice == .unavailable(.appleSpeech, .assetsMissing, alternatives: [.whisper]))
    }

    @Test(arguments: [false, true])
    func aCloudChoiceThatCannotRunStaysThatChoice(fallsBackAutomatically: Bool) {
        let choice = EngineSelector.choose(
            preferred: .cloud, fallsBackAutomatically: fallsBackAutomatically,
            candidates: [(.cloud, .permissionUnavailable), (.whisper, .ready)])
        #expect(choice == .unavailable(.cloud, .permissionUnavailable, alternatives: [.whisper]))
    }

    /// E12-S8: Cloud chosen for a request it cannot serve (here Automatic, which only local Whisper
    /// detects) is reported, not run on Whisper.
    @Test(arguments: [false, true])
    func aCloudChoiceThatCannotServeTheRequestIsNeverSwappedForALocalEngine(fallsBackAutomatically: Bool) {
        let choice = EngineSelector.choose(
            preferred: .cloud, fallsBackAutomatically: fallsBackAutomatically, candidates: [(.whisper, .ready)])
        #expect(choice == .unavailable(.cloud, .unsupported(.language), alternatives: []))
    }

    @Test func aFailedLocalEngineDoesNotOfferTheCloudEngine() async throws {
        let whisper = FakeRecognitionEngine(id: .whisper, script: .init(error: .engineFailure(code: 7)))
        let cloud = FakeRecognitionEngine(id: .cloud)
        let apple = FakeRecognitionEngine(id: .appleSpeech)
        let session = try TranscriptionPipelineTests.makeSession(engine: .whisper)
        let outcome = await TranscriptionPipeline(
            engines: [whisper, cloud, apple], delivery: FakeTextDelivery()
        ).process(session) { _ in }
        guard case .needsAttention(_, _, let alternatives, _) = outcome else {
            Issue.record("expected needsAttention, got \(outcome)")
            return
        }
        #expect(alternatives == [.appleSpeech])
    }

    /// E12-S8: a Cloud session for a language Cloud does not serve stops with a Cloud reason, even with a ready
    /// Whisper that could run it. Before, it ran on Whisper while the screen said audio went online.
    @Test func aCloudSessionIsNeverServedByALocalEngine() async throws {
        let whisper = FakeRecognitionEngine(id: .whisper, supportedLanguages: ["en"])
        let cloud = FakeRecognitionEngine(id: .cloud, supportedLanguages: ["te"])
        let session = try TranscriptionPipelineTests.makeSession(
            preference: EnginePreference(selected: .cloud, fallsBackAutomatically: true))
        let outcome = await TranscriptionPipeline(
            engines: [whisper, cloud], delivery: FakeTextDelivery()
        ).process(session) { _ in }
        #expect(whisper.recognizeCount == 0)
        #expect(cloud.recognizeCount == 0)
        guard case .needsAttention(.engineUnavailable(let id, let availability), _, let alternatives, _) = outcome
        else {
            Issue.record("expected the Cloud engine to be reported unavailable, got \(outcome)")
            return
        }
        #expect(id == .cloud)
        #expect(availability == .unsupported(.language))
        #expect(alternatives.isEmpty)
    }

    @Test func cloudFailuresHaveStableIdentifiersAndTheRightRetries() {
        let identifiers: [(RecognitionError, String)] = [
            (.cloudOffline, "recognition.cloud-offline"),
            (.cloudKeyRejected, "recognition.cloud-key-rejected"),
            (.cloudRateLimited, "recognition.cloud-rate-limited"),
            (.cloudQuotaExhausted, "recognition.cloud-quota-exhausted"),
            (.cloudServiceFailed, "recognition.cloud-service-failed"),
            (.subscriptionRequired, "recognition.subscription-required"),
            (.cloudUnavailable, "recognition.cloud-unavailable"),
        ]
        for (error, identifier) in identifiers {
            #expect(error.identifier == identifier)
        }
        #expect(RecognitionError.cloudOffline.isRetryable)
        #expect(RecognitionError.cloudRateLimited.isRetryable)
        #expect(RecognitionError.cloudServiceFailed.isRetryable)
        #expect(!RecognitionError.cloudKeyRejected.isRetryable)
        #expect(!RecognitionError.cloudQuotaExhausted.isRetryable)
        #expect(!RecognitionError.subscriptionRequired.isRetryable)
        #expect(!RecognitionError.cloudUnavailable.isRetryable, "a stopped service cannot be helped by trying at once")
    }

    @Test func aMissingKeyDoesNotAskForSpeechRecognitionAccess() {
        let actions = DictationIssue.engineUnavailable(.cloud, .permissionUnavailable)
            .actions(alternatives: [.whisper])
        #expect(actions == [.useEngine(.whisper), .chooseEngine, .saveAudio, .discard])
        #expect(!actions.contains(.allowSpeechRecognition))
    }

    @Test func aPassingCloudFailureOffersRetryAndAnotherEngine() {
        #expect(
            DictationIssue.recognitionFailed(.cloudOffline).actions(alternatives: [.whisper])
                == [.retry, .useEngine(.whisper), .saveAudio, .discard])
    }
}
