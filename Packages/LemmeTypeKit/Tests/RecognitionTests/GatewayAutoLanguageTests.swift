import Domain
import Foundation
import Recognition
import TestSupport
import Testing

/// E12-S8: when the gateway routes `auto`, Cloud speech works out the spoken language itself.
struct GatewayAutoLanguageTests {
    static let clip = CloudAudioClip(wav: Data("wav-bytes".utf8), seconds: 2)
    static let credential = CloudCredential(secret: "placeholder")
    let fixtures = RecordingFixtures()

    private func provider(_ listed: [String]) -> GatewaySpeechProvider {
        GatewaySpeechProvider(
            host: "gateway.test", languages: GatewayLanguages(store: FakeCloudLanguageStore(listed)),
            makeBoundary: { "B" })
    }

    private func answer(_ json: String) -> CloudHTTPResponse {
        CloudHTTPResponse(status: 200, body: Data(json.utf8))
    }

    @Test func autoTurnsOnDetectionWithoutBecomingALanguage() {
        let store = FakeCloudLanguageStore()
        let languages = GatewayLanguages(store: store)
        #expect(!languages.detectsLanguage)
        languages.update(["te", "auto", "hi"])
        #expect(languages.languages == ["te", "hi"], "auto is never offered as a language")
        #expect(languages.detectsLanguage)
        #expect(GatewayLanguages(store: store).detectsLanguage, "a new launch remembers it")
        languages.update(["te"])
        #expect(!languages.detectsLanguage, "a gateway that stops routing auto turns it off")
    }

    @Test func anAutomaticRequestSendsAutoOnlyWhenTheGatewayRoutesIt() throws {
        let need = RecognitionNeed(language: SpokenLanguages.automatic, task: .translateToEnglish)
        #expect(throws: RecognitionError.unsupported(.language)) {
            try provider(["te"]).request(for: Self.clip, need: need, credential: Self.credential)
        }
        let request = try provider(["te", "auto"]).request(for: Self.clip, need: need, credential: Self.credential)
        let body = String(bytes: request.body, encoding: .utf8) ?? ""
        #expect(body.contains("name=\"language\"\r\n\r\nauto\r\n"))
        #expect(body.contains("name=\"task\"\r\n\r\ntranslate\r\n"))
    }

    @Test func theEngineDetectsOnlyWhenTheGatewayRoutesAuto() {
        let languages = GatewayLanguages(store: FakeCloudLanguageStore(["te"]))
        let engine = CloudSpeechEngine(
            provider: GatewaySpeechProvider(host: "gateway.test", languages: languages),
            transport: FakeCloudSpeechTransport([]), credentials: FakeCloudCredentials())
        let need = RecognitionNeed(language: SpokenLanguages.automatic, task: .translateToEnglish)
        #expect(!engine.descriptor.supports(need))
        languages.update(["te", "auto"])
        #expect(engine.descriptor.supports(need))
        #expect(!engine.descriptor.supportedLanguages.contains("auto"))
    }

    @Test func theDetectedLanguageIsReadFromTheAnswer() {
        let gateway = provider(["auto"])
        #expect(gateway.spokenLanguage(from: answer(#"{"text":"Hello","language":"en-IN"}"#)) == "en")
        #expect(gateway.spokenLanguage(from: answer(#"{"text":"Hello"}"#)) == nil)
        #expect(gateway.spokenLanguage(from: CloudHTTPResponse(status: 500, body: Data())) == nil)
    }

    @Test(arguments: [("en", false), ("kn", true)])
    func englishSpeechIsNotTakenForATranslation(detected: String, translated: Bool) async throws {
        defer { fixtures.removeAll() }
        let engine = CloudSpeechEngine(
            provider: provider(["te", "auto"]),
            transport: FakeCloudSpeechTransport([
                .respond(status: 200, body: Data(#"{"text":"See you tomorrow","language":"\#(detected)"}"#.utf8))
            ]),
            credentials: FakeCloudCredentials(secret: "token"))
        let spoken = try fixtures.make(.tone(seconds: 1), language: SpokenLanguages.automatic)
        let request = RecognitionRequest(
            audio: spoken.audio, language: SpokenLanguages.automatic, task: .translateToEnglish)
        let transcript = try await engine.recognize(request) { _ in }
        #expect(transcript.text == "See you tomorrow")
        #expect(transcript.language == "en")
        #expect(transcript.spokenLanguage == detected)
        #expect(!SpokenLanguages.isEnglish(transcript.spokenLanguage ?? "") == translated)
    }
}
