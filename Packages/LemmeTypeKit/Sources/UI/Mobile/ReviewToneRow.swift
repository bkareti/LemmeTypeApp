#if os(iOS)
    import Domain
    import SwiftUI

    /// Original, Casual, Formal on the review screen (#189). Casual and Formal are rewritten on
    /// this device. A choice that needs the recording in another language asks first when that
    /// sends it to the cloud again.
    struct ReviewToneRow: View {
        let model: QuickDictationModel
        @State private var awaitingConsent: ToneChoice?

        var body: some View {
            VStack(alignment: .leading, spacing: 6) {
                // Not a segmented picker: that cannot disable Casual and Formal and keep Original.
                HStack(spacing: 8) {
                    ForEach(model.toneChoices, id: \.self) { choice in button(for: choice) }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel(
                    String(
                        localized: "Tone", bundle: .module, comment: "Label of the tone choices on the review screen")
                )
                .accessibilityIdentifier("quick.tone")
                if let message = model.toneUnavailableMessage {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("quick.tone-unavailable")
                }
                if model.canShowEnglish {
                    Button(
                        String(
                            localized: "Show English", bundle: .module,
                            comment: "Review button: go back to the English translation"),
                        systemImage: "character.bubble", action: model.showEnglish
                    )
                    .accessibilityIdentifier("quick.english")
                }
                if let failure = model.languageFailureMessage {
                    Label(failure, systemImage: "exclamationmark.triangle")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("quick.language-failure")
                }
            }
            .task { await model.refreshToneAvailability() }
            .confirmationDialog(
                awaitingConsent?.displayName ?? "",
                isPresented: Binding(get: { awaitingConsent != nil }, set: { if !$0 { awaitingConsent = nil } }),
                titleVisibility: .visible, presenting: awaitingConsent
            ) { choice in
                Button(
                    String(
                        localized: "Send Again", bundle: .module,
                        comment: "Confirms uploading the recording to the cloud again")
                ) { model.chooseTone(choice) }
                Button(String(localized: "Cancel", bundle: .module), role: .cancel) {}
            } message: { _ in
                Text(
                    String(
                        localized:
                            "This sends the recording to the cloud speech service again and uses some of your cloud allowance.",
                        bundle: .module,
                        comment: "Explains, before uploading again, what showing the text in another language costs"))
            }
        }

        private func button(for choice: ToneChoice) -> some View {
            let isSelected = model.selectedTone == choice
            return Button {
                if model.needsUpload(for: choice) { awaitingConsent = choice } else { model.chooseTone(choice) }
            } label: {
                Text(choice.displayName)
                    .fontWeight(isSelected ? .semibold : .regular)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity, minHeight: 32)
            }
            .buttonStyle(.bordered)
            // Primary, not secondary: grey words would look disabled, which Casual and Formal can be.
            .tint(isSelected ? .accentColor : .primary)
            .disabled(!model.isOffered(choice) && !isSelected)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
            .accessibilityIdentifier("quick.tone.\(choice.rawValue)")
        }
    }
#endif
