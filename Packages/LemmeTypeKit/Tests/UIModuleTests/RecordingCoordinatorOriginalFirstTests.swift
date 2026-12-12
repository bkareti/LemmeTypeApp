import Domain
import Foundation
import TestSupport
import Testing

@testable import Audio
@testable import UI

/// #189: a review that starts on Original and is then wanted in English, and how long its recording lives.
@MainActor
struct RecordingCoordinatorOriginalFirstTests {
    private let source = FakeAudioSource()
    private let feedback = FakeFeedback()
    private let processor = RecordingSpy()
    private let copier = FakeTextDelivery()
    private let storage = AudioSessionStorage(
        directory: FileManager.default.temporaryDirectory
            .appendingPathComponent("LemmeTypeTests-OriginalFirst-\(UUID().uuidString)", isDirectory: true))
    private let english = "Send me the file tomorrow"
    private let telugu = "నాకు file రేపు పంపు"

    private func cleanUp() { try? FileManager.default.removeItem(at: storage.directory) }

    private func speak(_ coordinator: RecordingCoordinator) async {
        coordinator.handle(.start(nil))
        await coordinator.settle()
        source.emitTone(seconds: 0.5)
        coordinator.handle(.stop)
        await coordinator.settle()
    }

    private func held(_ issue: DictationIssue, _ text: String?) -> DictationOutcome {
        .needsAttention(issue, engine: .cloud, alternatives: [], transcript: text)
    }

    private let formal = StyleOptions(tone: .professional)

    private var recordings: [URL] {
        (try? FileManager.default.contentsOfDirectory(at: storage.directory, includingPropertiesForKeys: nil)) ?? []
    }

    private func makeOriginalFirst(_ tone: ToneChoice = .original) -> RecordingCoordinator {
        let preferences = FakePreferences(dictationLanguage: "te", writingMode: .clean)
        preferences.defaultTone = tone
        return RecordingCoordinator(
            capture: AudioCaptureService(
                source: source, storage: storage,
                permissions: FakePermissions(statuses: [.microphone: .granted])),
            processor: processor, feedback: feedback, preferences: preferences, textCopier: copier,
            finishedDisplay: .milliseconds(50), failureDisplay: .milliseconds(50), offersToneChoices: true)
    }

    private var formalEnglish: DictationOutcome {
        .review(
            DictationReview(
                text: "Please send me the file tomorrow.", original: english, language: "en", style: formal,
                isTranslation: true), engine: .cloud)
    }

    @Test func formalAfterOriginalUploadsOnceAndThenDeletesTheRecording() async {
        defer { cleanUp() }
        processor.script([held(.reviewSpokenText(language: "te"), telugu), formalEnglish])
        let coordinator = makeOriginalFirst()
        await speak(coordinator)
        #expect(coordinator.reviewChoice == .original)
        #expect(recordings.count == 1, "kept: English can only be made from the recording")
        #expect(coordinator.needsUpload(for: .formal) && coordinator.needsUpload(for: .casual))

        coordinator.changeReviewTone(.formal)
        await coordinator.settle()

        #expect(processor.outputs == [.original, .english])
        #expect(processor.styles == [StyleOptions.none, formal])
        #expect(coordinator.reviewText == "Please send me the file tomorrow.")
        #expect(coordinator.reviewChoice == .formal)
        #expect(recordings.isEmpty)

        coordinator.changeReviewTone(.original)
        await coordinator.settle()
        #expect(coordinator.reviewText == telugu)
        #expect(!coordinator.needsUpload(for: .formal))
        coordinator.changeReviewTone(.formal)
        await coordinator.settle()
        #expect(coordinator.reviewText == "Please send me the file tomorrow.")
        #expect(processor.consumed.count == 2, "both texts are in memory: nothing is uploaded again")
        #expect(processor.restylings.isEmpty)
    }

    @Test func casualAfterFormalRewritesTheEnglishWordsWithoutTheRecording() async {
        defer { cleanUp() }
        processor.script([
            held(.reviewSpokenText(language: "te"), telugu), formalEnglish,
            .review(
                DictationReview(
                    text: "Hey, send me the file tomorrow", original: english, language: "en",
                    style: StyleOptions(tone: .casual)), engine: .cloud),
        ])
        let coordinator = makeOriginalFirst()
        await speak(coordinator)
        coordinator.changeReviewTone(.formal)
        await coordinator.settle()
        coordinator.changeReviewTone(.casual)
        await coordinator.settle()

        #expect(processor.restylings == [.init(text: english, style: StyleOptions(tone: .casual), language: "en")])
        #expect(coordinator.reviewChoice == .casual)
        #expect(processor.consumed.count == 2)
        coordinator.changeReviewTone(.original)
        await coordinator.settle()
        #expect(coordinator.reviewText == telugu, "a rewrite of a translation still knows what was spoken")
    }

    @Test func aFormalTranslationOffersOriginal() async {
        defer { cleanUp() }
        processor.script([formalEnglish, held(.reviewSpokenText(language: "te"), telugu)])
        let coordinator = makeOriginalFirst(.formal)
        await speak(coordinator)
        #expect(processor.outputs == [.english], "Formal is English")
        #expect(coordinator.reviewChoice == .formal)
        #expect(coordinator.canChoose(.original) && coordinator.needsUpload(for: .original))

        coordinator.changeReviewTone(.original)
        await coordinator.settle()

        #expect(processor.outputs == [.english, .original])
        #expect(processor.styles == [formal, StyleOptions.none], "Original is never rewritten")
        #expect(coordinator.reviewText == telugu)
        #expect(!coordinator.isEnglishWithoutToneChoice, "Formal leads back, so there is no second button")
        #expect(recordings.isEmpty)
    }

    @Test func aFailedOrCancelledUploadShowsTheSpokenTextAgainAndKeepsTheRecording() async {
        defer { cleanUp() }
        processor.script([
            held(.reviewSpokenText(language: "te"), telugu), held(.recognitionFailed(.cloudOffline), nil),
        ])
        let coordinator = makeOriginalFirst()
        await speak(coordinator)
        coordinator.changeReviewTone(.formal)
        await coordinator.settle()

        #expect(coordinator.reviewText == telugu)
        #expect(coordinator.reviewLanguageFailure == .recognitionFailed(.cloudOffline))
        #expect(coordinator.canChoose(.formal) && recordings.count == 1, "it can be tried again")

        processor.script([formalEnglish], delay: .milliseconds(300))
        coordinator.changeReviewTone(.formal)
        coordinator.requestCancel()
        await coordinator.settle()
        #expect(coordinator.reviewText == telugu)
        #expect(coordinator.reviewChoice == .original)
        #expect(recordings.count == 1)
    }

    @Test(arguments: [DictationAction.copyText, .discard])
    func copyAndDiscardDeleteTheKeptRecording(action: DictationAction) async {
        defer { cleanUp() }
        processor.script([held(.reviewSpokenText(language: "te"), telugu)])
        let coordinator = makeOriginalFirst()
        await speak(coordinator)
        #expect(recordings.count == 1)

        coordinator.perform(action)
        await coordinator.settle()

        #expect(recordings.isEmpty)
        #expect(copier.copied == (action == .copyText ? [telugu] : []))
    }

    @Test func theEndOfTheReviewDeletesTheKeptRecording() async {
        defer { cleanUp() }
        processor.script([held(.reviewSpokenText(language: "te"), telugu)])
        let coordinator = makeOriginalFirst()
        await speak(coordinator)
        coordinator.dismiss()
        #expect(recordings.isEmpty)
        #expect(coordinator.reviewText == nil)
    }

    @Test func onceTheRecordingIsGoneEnglishIsNotOffered() async {
        defer { cleanUp() }
        processor.script([held(.reviewSpokenText(language: "te"), telugu)])
        let coordinator = makeOriginalFirst()
        await speak(coordinator)
        coordinator.discardRecordingKeepingText()  // as after an Action Button dictation
        #expect(!coordinator.canChoose(.formal) && !coordinator.canChoose(.casual))
        #expect(coordinator.canChoose(.original))
    }
}
