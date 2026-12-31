import SwiftUI
import WatchTonightKit

/// Labeled URL text field with an inline validation footnote. Platform keyboard traits come from `urlFieldTraits()`.
struct URLSettingField: View {
    let title: LocalizedStringKey
    @Binding var text: String
    let prompt: String
    let isInvalid: Bool
    let onCommit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: WTSpacing.xs) {
            LabeledContent(title) {
                TextField(text: $text, prompt: Text(verbatim: prompt)) { Text(title) }
                    .labelsHidden()
                    .urlFieldTraits()
                    .multilineTextAlignment(.trailing)
                    .onSubmit(onCommit)
                    .accessibilityLabel(Text(title))
                    .accessibilityValue(Text(verbatim: text.isEmpty ? prompt : text))
            }
            if isInvalid {
                Label("Enter an http or https URL with a host.", systemImage: "exclamationmark.circle")
                    .font(.footnote)
                    .foregroundStyle(WTColor.negative)
                    .accessibilityLabel(Text("Invalid URL. Enter an http or https URL with a host."))
            }
        }
    }
}
