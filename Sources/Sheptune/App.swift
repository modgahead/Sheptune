import AppKit
import SwiftUI
import SheptuneCore

@main
struct SheptuneApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    private let controller = AppController.shared

    var body: some Scene {
        MenuBarExtra {
            MenuContent(controller: controller, showOnboarding: delegate.showOnboarding)
        } label: {
            Image(nsImage: controller.menuBarImage)
                .accessibilityLabel("Sheptune")
        }
        Settings {
            SettingsView(controller: controller)
        }
    }
}

private struct MenuContent: View {
    let controller: AppController
    let showOnboarding: () -> Void
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Text(controller.statusLine)
        Divider()
        Menu("Recent Dictations") {
            ForEach(controller.history) { entry in
                Button(Self.menuTitle(for: entry.text)) { controller.copyToClipboard(entry) }
            }
            if !controller.history.isEmpty { Divider() }
            Button("Clear") { controller.clearHistory() }
                .disabled(controller.history.isEmpty)
        }
        .disabled(controller.history.isEmpty)
        Divider()
        Button("Settings…") {
            // A menu-bar-only app is never frontmost, so bring it forward first.
            NSApp.activate()
            openSettings()
        }
        .keyboardShortcut(",")
        Button("Setup Guide…", action: showOnboarding)
        Divider()
        Button("Quit Sheptune") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }

    /// Menu items are single-line; long dictations are shortened. Choosing one copies it in full.
    private static func menuTitle(for text: String) -> String {
        let singleLine = text.replacingOccurrences(of: "\n", with: " ")
        return singleLine.count > 60 ? singleLine.prefix(60) + "…" : singleLine
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var onboardingWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        Preferences.registerDefaults()
        let controller = AppController.shared
        controller.start()
        let onboarded = UserDefaults.standard.bool(forKey: PrefKey.onboardingDone)
        // A model that is already on disk loads without asking; only the download needs consent.
        if onboarded || Transcriber.isDownloaded(Preferences.modelName) {
            controller.loadModel()
        }
        if !onboarded { showOnboarding() }
    }

    func showOnboarding() {
        if onboardingWindow == nil {
            let view = OnboardingView(controller: .shared) { [weak self] in
                UserDefaults.standard.set(true, forKey: PrefKey.onboardingDone)
                self?.onboardingWindow?.close()
            }
            let window = NSWindow(contentViewController: NSHostingController(rootView: view))
            window.title = "Sheptune Setup"
            window.styleMask = [.titled, .closable, .fullSizeContentView]
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.isReleasedWhenClosed = false
            window.center()
            onboardingWindow = window
        }
        NSApp.activate()
        onboardingWindow?.makeKeyAndOrderFront(nil)
        // Ask for the microphone straight away instead of waiting for a button click.
        AppController.shared.requestMicrophoneIfUndetermined()
    }
}
