import SwiftUI

/// First-run guide: the two permissions, the speech model, then a place to try dictation.
struct OnboardingView: View {
    let controller: AppController
    let onDone: () -> Void
    @State private var sample = ""
    @AppStorage(PrefKey.triggerKey) private var triggerKey = TriggerKey.rightOption

    private var allSet: Bool {
        controller.microphoneAuthorized && controller.accessibilityTrusted && controller.modelStatus == .ready
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            header

            VStack(spacing: 0) {
                StepRow(
                    title: "Microphone",
                    detail: "To hear you. Audio is transcribed on this Mac and never leaves it.",
                    done: controller.microphoneAuthorized
                ) {
                    Button("Allow…") { controller.requestMicrophone() }
                }
                Divider().padding(.leading, 44)
                StepRow(
                    title: "Accessibility",
                    detail: "To notice the dictation key in any app and paste text at your cursor.",
                    done: controller.accessibilityTrusted
                ) {
                    Button("Open Settings…") { controller.requestAccessibility() }
                }
                Divider().padding(.leading, 44)
                StepRow(
                    title: "Speech model",
                    detail: "A one-time 1.5 GB download, then a few minutes of preparation. After that, dictation works offline.",
                    done: controller.modelStatus == .ready
                ) {
                    modelControl
                }
            }
            .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 10))

            VStack(alignment: .leading, spacing: 8) {
                Text("Try it")
                    .font(.headline)
                Text("Click in the box, hold **\(triggerKey.shortTitle)**, speak, then release. Add **Shift** to have Claude tidy the text. Double-tap to keep recording hands-free.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                TextEditor(text: $sample)
                    .font(.body)
                    .frame(height: 72)
                    .scrollContentBackground(.hidden)
                    .padding(6)
                    .background(.background, in: .rect(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.separator))
                    .accessibilityLabel("Dictation test area")
            }
            .disabled(!allSet)
            .opacity(allSet ? 1 : 0.5)

            HStack {
                Spacer()
                Button(allSet ? "Done" : "Finish Later", action: onDone)
                    .keyboardShortcut(.defaultAction)
                    .controlSize(.large)
            }
        }
        .padding(24)
        .frame(width: 520)
    }

    private var header: some View {
        HStack(spacing: 14) {
            Image(systemName: "mic.fill")
                .font(.system(size: 24, weight: .medium))
                .foregroundStyle(.white)
                .frame(width: 52, height: 52)
                .background(.tint, in: .rect(cornerRadius: 12))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("Welcome to Sheptune")
                    .font(.title2.weight(.semibold))
                Text("Three quick steps and you can dictate anywhere.")
                    .foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder private var modelControl: some View {
        switch controller.modelStatus {
        case .notLoaded:
            Button("Download") { controller.loadModel() }
        case .downloading(let fraction):
            ProgressView(value: fraction)
                .frame(width: 110)
                .accessibilityLabel("Downloading speech model")
        case .loading:
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text("Preparing…").foregroundStyle(.secondary)
            }
        case .ready:
            EmptyView()
        case .failed(let message):
            Button("Retry") { controller.loadModel() }
                .help(message)
        }
    }
}

private struct StepRow<Control: View>: View {
    let title: String
    let detail: String
    let done: Bool
    @ViewBuilder let control: Control

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: done ? "checkmark.circle.fill" : "circle")
                .font(.title3)
                .foregroundStyle(done ? AnyShapeStyle(.green) : AnyShapeStyle(.tertiary))
                .frame(width: 20)
                .accessibilityLabel(done ? "Done" : "Not done")
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body.weight(.medium))
                Text(detail)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            if !done { control }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
    }
}
