import AppKit
import AVFoundation
import Observation
import os
import SheptuneCore

/// Owns the dictation flow: hotkey → record → transcribe → optional cleanup → insert.
@MainActor
@Observable
final class AppController {
    static let shared = AppController()

    enum Phase: Equatable {
        case idle
        case listening
        case transcribing
        case polishing
        case notice(String, isError: Bool)
    }

    enum ModelStatus: Equatable {
        case notLoaded
        case downloading(Double)
        case loading
        case ready
        case failed(String)
    }

    private(set) var phase: Phase = .idle
    /// Recent loudness values, oldest first, for the level meter.
    private(set) var levels: [Float] = Array(repeating: 0, count: AppController.meterBars)
    private(set) var isLocked = false
    private(set) var cleanupArmed = false
    private(set) var modelStatus: ModelStatus = .notLoaded
    private(set) var history: [History.Entry] = []
    private(set) var microphoneAuthorized = false
    private(set) var accessibilityTrusted = false

    static let meterBars = 9
    /// Recordings whose loudest moment is below this meter level are treated as silence,
    /// because Whisper invents text for silence. Kept low: the built-in microphone is quiet.
    private static let silencePeak: Float = 0.02
    private static let log = Logger(subsystem: "local.sheptune", category: "dictation")
    private static let minimumDuration = 0.35

    @ObservationIgnored private let recorder = Recorder()
    @ObservationIgnored private let transcriber = Transcriber()
    @ObservationIgnored private let historyStore = History(
        fileURL: Preferences.supportDirectory.appendingPathComponent("history.json"))
    @ObservationIgnored private lazy var hotkeys = HotkeyMonitor { [weak self] in self?.handle($0) }
    @ObservationIgnored private lazy var hud = HUDPanel(controller: self)
    @ObservationIgnored private lazy var cursorIndicator = CursorIndicator(controller: self)
    @ObservationIgnored private var permissionTimer: Timer?
    @ObservationIgnored private var noticeTask: Task<Void, Never>?
    @ObservationIgnored private var work: Task<Void, Never>?

    private init() {}

    // MARK: Lifecycle

    func start() {
        history = Preferences.keepHistory ? historyStore.load() : []
        recorder.onLevel = { [weak self] level in
            MainActor.assumeIsolated { self?.push(level) }
        }
        hotkeys.onStateChange = { [weak self] in
            guard let self else { return }
            isLocked = hotkeys.machine.isLocked
            cleanupArmed = hotkeys.machine.cleanupRequested && Preferences.cleanupEnabled
        }
        refreshPermissions()
        hotkeys.start()
        permissionTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshPermissions() }
        }
    }

    private func refreshPermissions() {
        microphoneAuthorized = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
        let trusted = AXIsProcessTrusted()
        if trusted != accessibilityTrusted {
            accessibilityTrusted = trusted
            // Key monitors installed before permission was granted never fire; reinstall.
            if trusted { hotkeys.start() }
        }
        if phase == .listening { hotkeys.releaseTriggerIfModifierIsUp() }
    }

    func requestMicrophone() {
        if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined {
            AVCaptureDevice.requestAccess(for: .audio) { _ in }
        } else {
            openSystemSettings("Privacy_Microphone")
        }
    }

    /// Shows the macOS microphone prompt if the user has not answered it yet.
    func requestMicrophoneIfUndetermined() {
        if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined {
            AVCaptureDevice.requestAccess(for: .audio) { _ in }
        }
    }

    func requestAccessibility() {
        let prompt = "AXTrustedCheckOptionPrompt" as CFString
        if !AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary) {
            openSystemSettings("Privacy_Accessibility")
        }
    }

    private func openSystemSettings(_ pane: String) {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") {
            NSWorkspace.shared.open(url)
        }
    }

    func loadModel() {
        switch modelStatus {
        case .downloading, .loading, .ready: return
        case .notLoaded, .failed: break
        }
        modelStatus = .downloading(0)
        Task {
            do {
                try await transcriber.load(model: Preferences.modelName) { fraction in
                    Task { @MainActor in
                        let controller = AppController.shared
                        guard case .downloading = controller.modelStatus else { return }
                        controller.modelStatus = fraction >= 1 ? .loading : .downloading(fraction)
                    }
                }
                modelStatus = .ready
            } catch {
                modelStatus = .failed(error.localizedDescription)
            }
        }
    }

    // MARK: Dictation

    private func handle(_ action: HotkeyStateMachine.Action) {
        switch action {
        case .start: beginRecording()
        case .stop(let cleanup): finishRecording(cleanup: cleanup)
        case .cancel: cancelRecording()
        case .scheduleTapTimeout: break
        }
    }

    private func beginRecording() {
        guard phase == .idle || isNotice else {
            // Still working on the previous dictation.
            hotkeys.reset()
            NSSound.beep()
            return
        }
        guard microphoneAuthorized else {
            hotkeys.reset()
            return show(notice: "Microphone access is off", isError: true)
        }
        guard modelStatus == .ready else {
            hotkeys.reset()
            return show(notice: modelNotReadyMessage, isError: modelStatusIsFailure)
        }
        do {
            levels = Array(repeating: 0, count: Self.meterBars)
            try recorder.start()
            noticeTask?.cancel()
            setPhase(.listening)
            if Preferences.playSounds { NSSound(named: "Tink")?.play() }
        } catch {
            hotkeys.reset()
            show(notice: error.localizedDescription, isError: true)
        }
    }

    private func cancelRecording() {
        guard phase == .listening else { return }
        recorder.stop()
        setPhase(.idle)
    }

    private func finishRecording(cleanup: Bool) {
        guard phase == .listening else { return }
        let (samples, peak) = recorder.stop()
        if Preferences.playSounds { NSSound(named: "Pop")?.play() }

        let duration = Double(samples.count) / Recorder.sampleRate
        Self.log.info("recorded \(duration, format: .fixed(precision: 2), privacy: .public) s, peak \(peak, format: .fixed(precision: 3), privacy: .public)")
        // Say which check failed, so a microphone problem is not mistaken for a speech problem.
        guard !samples.isEmpty else {
            return show(notice: "No sound from the microphone", isError: true)
        }
        guard duration >= Self.minimumDuration else {
            return show(notice: "Too short. Keep holding while you speak", isError: false)
        }
        guard peak >= Self.silencePeak else {
            return show(notice: "Too quiet. Check the input level", isError: true)
        }

        setPhase(.transcribing)
        let language = Preferences.language.code
        let vocabulary = Preferences.vocabulary
        let shouldClean = cleanup && Preferences.cleanupEnabled
        let cleaner = Preferences.cleaner

        work = Task {
            do {
                var text = try await transcriber.transcribe(samples, language: language, vocabulary: vocabulary)
                Self.log.info("transcribed \(text.count, privacy: .public) characters")
                guard !text.isEmpty else {
                    return show(notice: "No speech recognised", isError: false)
                }
                var cleanupFailed = false
                if shouldClean {
                    setPhase(.polishing)
                    do {
                        text = try await cleaner.clean(text)
                    } catch {
                        cleanupFailed = true
                    }
                }
                deliver(text, cleanupFailed: cleanupFailed)
            } catch {
                Self.log.error("transcription failed: \(error.localizedDescription, privacy: .public)")
                show(notice: "Transcription failed", isError: true)
            }
        }
    }

    private func deliver(_ text: String, cleanupFailed: Bool) {
        if Preferences.keepHistory { history = historyStore.add(text) }
        switch Inserter.insert(text) {
        case .pasted:
            if cleanupFailed {
                show(notice: "Cleanup unavailable. Inserted as spoken", isError: true)
            } else {
                setPhase(.idle)
            }
        case .copiedOnly(let reason):
            show(notice: reason, isError: true)
        }
    }

    // MARK: History

    func copyToClipboard(_ entry: History.Entry) {
        Inserter.copy(entry.text, transient: false)
    }

    func clearHistory() {
        historyStore.clear()
        history = []
    }

    // MARK: Presentation

    var statusLine: String {
        if !microphoneAuthorized { return "Microphone access needed" }
        if !accessibilityTrusted { return "Accessibility access needed" }
        switch modelStatus {
        case .ready: return "Hold \(Preferences.triggerKey.shortTitle) to dictate"
        default: return modelNotReadyMessage
        }
    }

    /// The sheep while ready or recording; a system symbol while busy or not set up.
    var menuBarImage: NSImage {
        switch phase {
        case .listening: return MenuBarIcon.listening
        case .transcribing, .polishing: return Self.symbol("ellipsis")
        case .idle, .notice:
            let ready = modelStatus == .ready && microphoneAuthorized && accessibilityTrusted
            return ready ? MenuBarIcon.idle : Self.symbol("mic.slash")
        }
    }

    private static func symbol(_ name: String) -> NSImage {
        NSImage(systemSymbolName: name, accessibilityDescription: nil) ?? MenuBarIcon.idle
    }

    private var modelNotReadyMessage: String {
        switch modelStatus {
        case .notLoaded: "Speech model not set up"
        case .downloading(let fraction): "Downloading speech model \(Int(fraction * 100))%"
        case .loading: "Preparing speech model…"
        case .ready: "Ready"
        case .failed: "Speech model failed to load"
        }
    }

    private var modelStatusIsFailure: Bool {
        if case .failed = modelStatus { return true }
        return false
    }

    private var isNotice: Bool {
        if case .notice = phase { return true }
        return false
    }

    private func push(_ level: Float) {
        guard phase == .listening else { return }
        levels.removeFirst()
        levels.append(level)
    }

    private func setPhase(_ newPhase: Phase) {
        phase = newPhase
        newPhase == .idle ? hud.hide() : hud.show()
        switch newPhase {
        case .listening, .transcribing, .polishing: cursorIndicator.show()
        case .idle, .notice: cursorIndicator.hide()
        }
        announce(newPhase)
    }

    private func show(notice text: String, isError: Bool) {
        noticeTask?.cancel()
        setPhase(.notice(text, isError: isError))
        noticeTask = Task {
            try? await Task.sleep(for: .seconds(2.5))
            guard !Task.isCancelled, isNotice else { return }
            setPhase(.idle)
        }
    }

    /// Speaks state changes for VoiceOver users; the HUD itself never takes focus.
    private func announce(_ phase: Phase) {
        let text: String
        switch phase {
        case .idle: return
        case .listening: text = "Listening"
        case .transcribing: text = "Transcribing"
        case .polishing: text = "Polishing"
        case .notice(let message, _): text = message
        }
        NSAccessibility.post(
            element: NSApp as Any,
            notification: .announcementRequested,
            userInfo: [
                .announcement: text,
                .priority: NSAccessibilityPriorityLevel.high.rawValue,
            ])
    }
}
