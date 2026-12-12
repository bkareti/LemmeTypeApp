import Domain

extension WritingMode {
    var displayName: String {
        switch self {
        case .exact: String(localized: "Exact Dictation", bundle: .module)
        case .clean: String(localized: "Clean Writing", bundle: .module)
        }
    }
}

extension DictationMode {
    /// Built-in names are localized; custom modes show the user's name.
    public var displayName: String {
        switch id {
        case .exact: WritingMode.exact.displayName
        case .clean: WritingMode.clean.displayName
        case .properEnglish:
            String(
                localized: "Proper English", bundle: .module,
                comment: "A built-in mode name: English dictation with its grammar corrected")
        case .message:
            String(
                localized: "Message", bundle: .module,
                comment: "Noun: a short chat-style message format and a built-in mode name")
        default: name
        }
    }
}

extension DictationIssue {
    /// Concise, actionable text for the overlay. Never includes dictated text.
    var userMessage: String {
        switch self {
        case .recognitionFailed(.noSpeechDetected):
            String(localized: "No speech was detected.", bundle: .module)
        case .recognitionFailed(.silentAudio):
            String(
                localized:
                    "The microphone didn’t pick up any sound. Check that it isn’t muted or in use by a call or another app, then try again.",
                bundle: .module)
        case .recognitionFailed(.languageUncertain):
            String(
                localized:
                    "LemmeType couldn’t tell which language you spoke. Choose it and your recording is used again.",
                bundle: .module)
        case .languageUnavailable(let readiness):
            readiness.userMessage
        case .reviewTranslation:
            String(
                localized: "Read the translation. Nothing is inserted until you choose Insert or Copy.",
                bundle: .module)
        case .reviewText, .reviewSpokenText:
            String(
                localized: "Read your dictation. It is copied only when you choose Copy, and never sent.",
                bundle: .module)
        case .subscriptionRequired(let reason):
            reason.userMessage
        case .reviewRewrite(let notice):
            notice?.userMessage
                ?? String(
                    localized: "Read the rewrite. Nothing is inserted until you choose Insert or Copy.",
                    bundle: .module)
        case .engineUnavailable(.cloud, .permissionUnavailable):
            String(
                localized:
                    "Cloud speech needs an active LemmeType subscription and your agreement in Settings. Your recording is kept.",
                bundle: .module, comment: "Shown when the cloud speech engine cannot run: no agreement or subscription")
        case .engineUnavailable(.cloud, .unsupported(.language)):
            String(
                localized:
                    "Cloud speech doesn’t offer this language yet. Choose a language in Settings › Dictation, or try again later. Your recording is kept.",
                bundle: .module,
                comment:
                    "Shown when a Cloud dictation asks for a language, or Automatic, that the speech service does not offer"
            )
        case .recognitionFailed(.cloudOffline):
            String(
                localized: "Couldn’t reach the cloud speech service. Check your connection. Your recording is kept.",
                bundle: .module, comment: "Shown when the cloud speech service cannot be reached")
        case .recognitionFailed(.cloudKeyRejected):
            String(
                localized: "LemmeType couldn’t confirm your subscription for cloud speech. Your recording is kept.",
                bundle: .module, comment: "Shown when the cloud speech gateway refuses the access token")
        case .recognitionFailed(.subscriptionRequired):
            String(
                localized: "Cloud speech needs an active LemmeType subscription or free trial. Your recording is kept.",
                bundle: .module, comment: "Shown when cloud speech is used without a subscription")
        case .recognitionFailed(.cloudRateLimited):
            String(
                localized: "The cloud speech service is busy. Try again in a moment. Your recording is kept.",
                bundle: .module, comment: "Shown when the cloud speech provider rate limits requests")
        case .recognitionFailed(.cloudQuotaExhausted):
            String(
                localized:
                    "You’ve used this period’s Cloud speech allowance. It starts again when your subscription renews. Your recording is kept.",
                bundle: .module, comment: "Shown when the cloud speech allowance for the billing period is used up")
        case .recognitionFailed(.cloudUnavailable):
            String(
                localized: "Cloud speech is unavailable right now. Try again later. Your recording is kept.",
                bundle: .module, comment: "Shown when the cloud speech gateway has stopped cloud speech for now")
        case .recognitionFailed(.unsupported(.language)):
            String(
                localized: "The selected engine doesn’t support this language. Your recording is kept.",
                bundle: .module, comment: "Shown when the chosen engine cannot recognise the dictation language")
        case .recognitionFailed(.cloudServiceFailed):
            String(
                localized: "The cloud speech service couldn’t process this recording. Your recording is kept.",
                bundle: .module, comment: "Shown when the cloud speech provider fails")
        case .recognitionFailed(.permissionDenied), .engineUnavailable(_, .permissionUnavailable):
            String(
                localized: "Apple Speech needs Speech Recognition access. Your recording is kept until you decide.",
                bundle: .module)
        case .recognitionFailed(.assetsMissing), .engineUnavailable(_, .assetsMissing):
            String(localized: "The selected engine’s model isn’t installed. Your recording is kept.", bundle: .module)
        case .recognitionFailed(.unsupported), .engineUnavailable(_, .unsupported):
            String(
                localized: "The selected engine isn’t available on \(DeviceWords.thisDevice). Your recording is kept.",
                bundle: .module)
        case .recognitionFailed, .engineUnavailable:
            String(localized: "Transcription failed. Your recording is kept so you can try again.", bundle: .module)
        case .noEngineAvailable:
            String(localized: "No on-device engine is ready. Set one up in Settings.", bundle: .module)
        case .deliveryFailed(.targetChanged):
            String(
                localized: "The field you were typing in changed, so nothing was inserted. Copy the text or retry.",
                bundle: .module)
        case .deliveryFailed(.secureField):
            String(localized: "LemmeType never types into password fields. Copy the text instead.", bundle: .module)
        case .deliveryFailed(.permissionMissing):
            String(localized: "Accessibility access is needed to insert text. Copy it for now.", bundle: .module)
        case .deliveryFailed(.noTarget):
            String(localized: "There was no text field to insert into. Copy the text instead.", bundle: .module)
        case .deliveryFailed(.unsupported):
            String(localized: "This field doesn’t accept inserted text. Copy it instead.", bundle: .module)
        case .deliveryFailed(.pasteTimedOut):
            String(
                localized:
                    "The app didn’t take the pasted text in time. Your clipboard was put back; copy the text to paste it yourself.",
                bundle: .module)
        case .deliveryFailed(.clipboardUnsupported):
            String(
                localized:
                    "Your clipboard holds something LemmeType can’t put back, so it wasn’t used. Copying the text will replace it.",
                bundle: .module)
        case .deliveryFailed(.failed):
            String(
                localized: "LemmeType couldn’t confirm the text was inserted. Check the field, or copy the text.",
                bundle: .module)
        case .editingUnavailable(let reason):
            reason.editingMessage
        case .rewriterUnavailable(let availability):
            availability.userMessage
        case .rewriteFailed(.refused):
            String(
                localized: "The on-device model declined this edit. Your text is unchanged.", bundle: .module)
        case .rewriteFailed(.tooLong):
            String(localized: "The selection is too long to edit. Select less text.", bundle: .module)
        case .rewriteFailed:
            String(localized: "The edit didn’t work. Your text is unchanged.", bundle: .module)
        }
    }
}

extension ContextBlockReason {
    /// Why a voice edit can't start.
    var editingMessage: String {
        switch self {
        case .noSelection, .unreadable:
            String(localized: "Select the text you want to change, then press the shortcut.", bundle: .module)
        case .selectionTooLong:
            String(localized: "The selection is too long to edit. Select less text.", bundle: .module)
        case .secureField, .secureInput:
            String(localized: "LemmeType never reads password fields.", bundle: .module)
        case .sensitiveApp:
            String(localized: "LemmeType never reads text in password managers.", bundle: .module)
        case .excludedApp:
            String(localized: "You turned off context for this app in Settings › Context.", bundle: .module)
        case .editingDisabled, .disabled:
            String(localized: "Voice editing is turned off in Settings › Context.", bundle: .module)
        case .noAccessibility:
            String(localized: "Voice editing needs Accessibility access.", bundle: .module)
        }
    }
}

extension ContextCapture {
    /// The overlay's context line; `nil` when there is nothing worth saying
    /// (not requested, or formatting context switched off by the user).
    var statusText: String? {
        switch self {
        case .notRequested, .blocked(.disabled, _), .captured(_, .editing), .blocked(_, .editing):
            nil
        case .captured(_, .formatting):
            String(localized: "Using text near the cursor", bundle: .module)
        case .blocked(.excludedApp, _):
            String(localized: "Context off for this app", bundle: .module)
        case .blocked(.sensitiveApp, _), .blocked(.secureField, _), .blocked(.secureInput, _):
            String(localized: "Context not read here (private field or app)", bundle: .module)
        case .blocked:
            String(localized: "Context not available in this field", bundle: .module)
        }
    }
}

extension RewriterAvailability {
    var userMessage: String {
        switch self {
        case .ready:
            String(localized: "The on-device model is ready.", bundle: .module)
        case .notEnabled:
            String(
                localized:
                    "Voice editing needs Apple Intelligence. Turn it on in System Settings › Apple Intelligence & Siri.",
                bundle: .module)
        case .deviceNotEligible:
            String(
                localized: "This Mac can’t run Apple’s on-device model, so voice editing isn’t available.",
                bundle: .module)
        case .modelNotReady:
            String(
                localized: "Apple’s on-device model is still getting ready. Try again in a few minutes.",
                bundle: .module)
        case .unsupportedLanguage:
            String(localized: "The on-device model doesn’t support your dictation language yet.", bundle: .module)
        case .unavailable:
            String(localized: "Voice editing isn’t available right now.", bundle: .module)
        }
    }
}

extension DictationAction {
    func title(engineName: (RecognitionEngineID) -> String) -> String {
        switch self {
        case .retry:
            String(localized: "Retry", bundle: .module, comment: "Button label (verb): try the same step again")
        case .useEngine(let engine): String(localized: "Use \(engineName(engine))", bundle: .module)
        case .allowSpeechRecognition: String(localized: "Allow Speech Recognition", bundle: .module)
        case .chooseEngine: String(localized: "Choose Engine…", bundle: .module)
        case .saveAudio: String(localized: "Save Audio…", bundle: .module)
        case .copyText: String(localized: "Copy Text", bundle: .module)
        case .retryDelivery: String(localized: "Retry Insert", bundle: .module)
        case .openPermissions, .openContextSettings, .useLanguage, .chooseLanguage, .insertText, .useOriginal,
            .regenerate, .openSubscription:
            settingsTitle
        case .discard:
            String(
                localized: "Discard", bundle: .module,
                comment: "Button label (verb): throw away the text without using it")
        }
    }

    /// Titles of the choices that open Settings, pick a language, or insert reviewed text.
    private var settingsTitle: String {
        switch self {
        case .openPermissions: String(localized: "Open Permissions", bundle: .module)
        case .openContextSettings: String(localized: "Context Settings…", bundle: .module)
        case .openSubscription:
            String(
                localized: "See Subscription Options", bundle: .module,
                comment: "Button that opens the subscription offer when dictation needs one")
        case .useLanguage(let code):
            String(
                localized: "Use \(SpokenLanguages.language(for: code)?.englishName ?? code)", bundle: .module)
        case .chooseLanguage: String(localized: "Language Settings…", bundle: .module)
        case .useOriginal: String(localized: "Use Original", bundle: .module)
        case .regenerate: String(localized: "Regenerate", bundle: .module)
        default:
            String(
                localized: "Insert", bundle: .module,
                comment: "Button label (verb): type the text into the app that was in front")
        }
    }

    /// Stable accessibility identifier suffix.
    var identifier: String {
        switch self {
        case .retry: "retry"
        case .useEngine(let engine): "use-\(engine.rawValue)"
        case .allowSpeechRecognition: "allow-speech"
        case .chooseEngine: "choose-engine"
        case .saveAudio: "save-audio"
        case .copyText: "copy-text"
        case .retryDelivery: "retry-delivery"
        case .openPermissions: "open-permissions"
        case .openSubscription: "open-subscription"
        case .openContextSettings: "open-context-settings"
        case .useLanguage(let code): "use-language-\(code)"
        case .chooseLanguage: "choose-language"
        case .insertText: "insert-text"
        case .useOriginal: "use-original"
        case .regenerate: "regenerate"
        case .discard: "discard"
        }
    }
}

extension RecognitionEngineID {
    /// Display name for engine pickers and buttons.
    var displayName: String {
        switch self {
        case .appleSpeech: String(localized: "Apple Speech", bundle: .module)
        case .whisper: String(localized: "Whisper", bundle: .module)
        case .cloud:
            String(
                localized: "Cloud", bundle: .module, comment: "The name of the speech engine that sends audio online")
        default: rawValue
        }
    }
}

extension DeliveryMethod {
    /// Announced to VoiceOver and shown under "Done".
    var announcement: String {
        switch self {
        case .accessibility: String(localized: "Text inserted.", bundle: .module)
        case .paste: String(localized: "Text pasted.", bundle: .module)
        case .copied: String(localized: "Text copied. Press ⌘V to paste it.", bundle: .module)
        }
    }
}

extension WritingMode {
    /// Plain-language behaviour, shown before the user picks a mode.
    var summary: String {
        switch self {
        case .exact:
            String(
                localized: "Types exactly the words that were recognised. Only extra spaces are removed.",
                bundle: .module)
        case .clean:
            String(
                localized:
                    "Adds capitals and end punctuation, turns spoken “comma” or “new line” into punctuation, and drops “um”, repeated words, and clear self-corrections like “Tuesday—sorry—Wednesday”. Numbers, links, email addresses, code, and quotes are never changed.",
                bundle: .module)
        }
    }
}

extension ProcessingPhase {
    var title: String {
        switch self {
        case .preparingEngine: String(localized: "Preparing…", bundle: .module)
        case .recognizing: String(localized: "Transcribing…", bundle: .module)
        case .writing: String(localized: "Writing…", bundle: .module)
        case .rewriting: String(localized: "Rewriting on \(DeviceWords.thisDevice)…", bundle: .module)
        case .delivering: String(localized: "Inserting…", bundle: .module)
        }
    }
}

extension EntitlementBlockReason {
    /// Plain words for why dictation is not available, naming the way forward.
    var userMessage: String {
        switch self {
        case .noSubscription:
            String(
                localized: "Dictation needs a free trial or a subscription. Your settings and data are untouched.",
                bundle: .module, comment: "Shown when dictation is refused because there is no subscription")
        case .expired:
            String(
                localized:
                    "Your subscription has ended. Subscribe to keep dictating. Your settings and data are untouched.",
                bundle: .module, comment: "Shown when dictation is refused because the subscription ended")
        case .revoked:
            String(
                localized: "Your subscription was refunded. Subscribe again to keep dictating.", bundle: .module,
                comment: "Shown when dictation is refused because the subscription was refunded")
        case .paymentProblem:
            String(
                localized: "There is a problem with your payment. Update your payment method to keep dictating.",
                bundle: .module, comment: "Shown when dictation is refused because a renewal payment failed")
        case .unconfirmed:
            String(
                localized: "LemmeType couldn’t check your subscription yet. Try again in a moment.", bundle: .module,
                comment: "Shown when dictation is refused because the subscription could not be checked")
        }
    }
}
