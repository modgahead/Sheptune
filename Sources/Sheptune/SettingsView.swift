import ServiceManagement
import SwiftUI
import SheptuneCore

struct SettingsView: View {
    let controller: AppController

    var body: some View {
        TabView {
            Tab("General", systemImage: "gearshape") { GeneralPane(controller: controller) }
            Tab("Shortcut", systemImage: "keyboard") { ShortcutPane() }
            Tab("Transcription", systemImage: "waveform") { TranscriptionPane(controller: controller) }
            Tab("Cleanup", systemImage: "sparkles") { CleanupPane() }
        }
        .formStyle(.grouped)
        .frame(width: 520)
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct GeneralPane: View {
    let controller: AppController
    @AppStorage(PrefKey.playSounds) private var playSounds = false
    @AppStorage(PrefKey.keepHistory) private var keepHistory = true
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?

    var body: some View {
        Form {
            Section {
                Toggle("Open at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, enabled in setLaunchAtLogin(enabled) }
                if let loginError {
                    Text(loginError).font(.callout).foregroundStyle(.red)
                }
                Toggle("Play sounds when recording starts and stops", isOn: $playSounds)
            }
            Section {
                Toggle("Keep the last \(History.limit) dictations", isOn: $keepHistory)
                    .onChange(of: keepHistory) { _, keep in
                        if !keep { controller.clearHistory() }
                    }
            } footer: {
                Text("Stored only on this Mac, so you can copy a dictation again from the menu bar if a paste goes wrong.")
            }
            Section("Permissions") {
                PermissionRow(title: "Microphone", granted: controller.microphoneAuthorized) {
                    controller.requestMicrophone()
                }
                PermissionRow(title: "Accessibility", granted: controller.accessibilityTrusted) {
                    controller.requestAccessibility()
                }
            }
        }
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            loginError = nil
        } catch {
            loginError = "Couldn't change the login item. Move Sheptune to the Applications folder and try again."
            launchAtLogin = SMAppService.mainApp.status == .enabled
        }
    }
}

private struct PermissionRow: View {
    let title: String
    let granted: Bool
    let request: () -> Void

    var body: some View {
        LabeledContent(title) {
            if granted {
                Label("Allowed", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            } else {
                Button("Allow…", action: request)
            }
        }
    }
}

private struct ShortcutPane: View {
    @AppStorage(PrefKey.triggerKey) private var triggerKey = TriggerKey.rightOption

    var body: some View {
        Form {
            Section {
                Picker("Dictation key", selection: $triggerKey) {
                    ForEach(TriggerKey.allCases) { Text($0.title).tag($0) }
                }
            } footer: {
                if triggerKey == .fn {
                    Text("Set System Settings › Keyboard › “Press 🌐 key to” to “Do Nothing”, or macOS will also react to the key.")
                }
            }
            Section("How it works") {
                LabeledContent("Hold", value: "Record while held, insert on release")
                LabeledContent("Hold + Shift", value: "Insert after Claude cleanup")
                LabeledContent("Double-tap", value: "Record hands-free; tap again to finish")
                LabeledContent("Esc", value: "Cancel the recording")
            }
        }
    }
}

private struct TranscriptionPane: View {
    let controller: AppController
    @AppStorage(PrefKey.language) private var language = DictationLanguage.auto
    @AppStorage(PrefKey.vocabulary) private var vocabulary = ""

    var body: some View {
        Form {
            Section {
                Picker("Language", selection: $language) {
                    ForEach(DictationLanguage.allCases) { Text($0.title).tag($0) }
                }
            } footer: {
                Text("Automatic detection handles sentences that mix languages. Pick one language if you only dictate in it; short phrases are then recognised more reliably.")
            }
            Section {
                TextField("Vocabulary", text: $vocabulary, prompt: Text("Kubernetes, PostgreSQL, Олена"), axis: .vertical)
                    .lineLimit(2...4)
            } footer: {
                Text("Names and terms, separated by commas, that should be spelled exactly this way.")
            }
            Section("Speech model") {
                LabeledContent("Model", value: "Whisper large-v3 turbo")
                LabeledContent("Status") { modelStatus }
            }
        }
    }

    @ViewBuilder private var modelStatus: some View {
        switch controller.modelStatus {
        case .ready:
            Label("Ready, runs on this Mac", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
        case .downloading(let fraction):
            ProgressView(value: fraction).frame(width: 140)
        case .loading:
            Text("Preparing…").foregroundStyle(.secondary)
        case .notLoaded:
            Button("Download (1.5 GB)") { controller.loadModel() }
        case .failed(let message):
            VStack(alignment: .trailing, spacing: 4) {
                Text(message).font(.callout).foregroundStyle(.red).multilineTextAlignment(.trailing)
                Button("Retry") { controller.loadModel() }
            }
        }
    }
}

private struct CleanupPane: View {
    @AppStorage(PrefKey.cleanupEnabled) private var enabled = true
    @AppStorage(PrefKey.claudePath) private var claudePath = Cleaner.defaultExecutablePath
    @AppStorage(PrefKey.cleanupPrompt) private var prompt = Cleaner.defaultPrompt
    @State private var testState = TestState.idle

    private enum TestState: Equatable {
        case idle, running
        case passed(String, seconds: Double)
        case failed(String)
    }

    private static let testSample = "so um давай зробимо пул реквест on friday no wait thursday і задеплоїмо на продакшн"

    private var claudeFound: Bool {
        FileManager.default.isExecutableFile(atPath: (claudePath as NSString).expandingTildeInPath)
    }

    var body: some View {
        Form {
            Section {
                Toggle("Clean up with Claude when Shift is held", isOn: $enabled)
            } footer: {
                Text("Uses the Claude Code sign-in on this Mac; no API key. Only the transcribed text is sent, never audio. Adds about 2–3 seconds.")
            }
            Section {
                TextField("Claude Code path", text: $claudePath)
                    .font(.body.monospaced())
                    .autocorrectionDisabled()
                LabeledContent("Status") {
                    if claudeFound {
                        Label("Found", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                    } else {
                        Label("Not found at this path", systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                    }
                }
                LabeledContent {
                    Button(testState == .running ? "Testing…" : "Run Test") { runTest() }
                        .disabled(testState == .running || !claudeFound)
                } label: {
                    Text("Test")
                    testResult
                }
            }
            Section {
                TextEditor(text: $prompt)
                    .font(.callout.monospaced())
                    .frame(height: 150)
                    .accessibilityLabel("Cleanup instructions")
                Button("Restore Default Instructions") { prompt = Cleaner.defaultPrompt }
                    .disabled(prompt == Cleaner.defaultPrompt)
            } header: {
                Text("Instructions for Claude")
            }
            .disabled(!enabled)
        }
    }

    @ViewBuilder private var testResult: some View {
        switch testState {
        case .idle, .running:
            Text("“\(Self.testSample)”")
        case .passed(let text, let seconds):
            Text("\(text)\n\(seconds, format: .number.precision(.fractionLength(1))) s")
        case .failed(let message):
            Text(message).foregroundStyle(.red)
        }
    }

    private func runTest() {
        testState = .running
        let cleaner = Cleaner(executablePath: claudePath, prompt: prompt)
        Task {
            let started = Date()
            do {
                let text = try await cleaner.clean(Self.testSample)
                testState = .passed(text, seconds: Date().timeIntervalSince(started))
            } catch Cleaner.Failure.timedOut {
                testState = .failed("Claude did not answer within 15 seconds.")
            } catch Cleaner.Failure.failed(_, let message) {
                testState = .failed(message.isEmpty ? "Claude Code reported an error." : message)
            } catch {
                testState = .failed("Claude Code could not be run.")
            }
        }
    }
}
