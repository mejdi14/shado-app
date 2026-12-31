import SwiftUI

struct BreathingInstructions: View {
    @ObservedObject var session: BreathingSession
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(session.technique.title).font(.system(size: 20, weight: .semibold))
            Text(session.instructions)
            Text(session.safetyNote).foregroundStyle(.secondary)
            Button("done") { dismiss() }
                .keyboardShortcut(.cancelAction)
                .buttonStyle(PillStyle(compact: true))
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .font(.system(size: 13))
        .foregroundStyle(Color.ink)
        .lineSpacing(3)
        .frame(width: 278)
        .fixedSize(horizontal: false, vertical: true)
        .padding(20)
        .background(Color.surface)
    }
}

struct BreathingSettings: View {
    @ObservedObject var session: BreathingSession
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(session.technique.title).font(.system(size: 20, weight: .semibold))
            ForEach(session.parameters) { parameter in
                row(parameter)
            }
            Divider()
            HStack {
                Button("reset timing") { session.resetDefaults() }
                    .buttonStyle(PillStyle(compact: true))
                Spacer()
                Button("done") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                    .buttonStyle(PillStyle(primary: true, compact: true))
            }
        }
        .font(.system(size: 13))
        .foregroundStyle(Color.ink)
        .frame(width: 300)
        .padding(20)
        .background(Color.surface)
        .disabled(!session.canEdit)
    }

    private func row(_ parameter: BreathingParameter) -> some View {
        let selection = Binding(get: {
            session.parameters.first(where: { $0.id == parameter.id })?.value ?? parameter.value
        }, set: { session.setValue($0, for: parameter) })
        return HStack {
            Text(parameter.title)
            Spacer()
            if parameter.choices.isEmpty {
                Text(parameter.displayValue).monospacedDigit()
                Stepper(parameter.title, value: selection, in: parameter.range)
                    .labelsHidden()
                    .accessibilityLabel(parameter.title)
                    .accessibilityValue(parameter.displayValue)
            } else {
                Segmented(options: parameter.choices.enumerated().map { ($0.offset, $0.element) },
                          selection: selection)
                    .frame(width: 156)
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel(parameter.title)
            }
        }
    }
}
