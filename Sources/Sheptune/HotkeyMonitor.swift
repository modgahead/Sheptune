import AppKit
import SheptuneCore

/// Watches the keyboard system-wide and feeds the trigger key into `HotkeyStateMachine`.
/// Global key monitoring only delivers events once the app has Accessibility permission.
@MainActor
final class HotkeyMonitor {
    private(set) var machine = HotkeyStateMachine()
    private var monitors: [Any] = []
    private var triggerIsDown = false
    /// Identifies the latest tap timer, so timers left over from earlier taps are ignored.
    private var tapGeneration = 0
    private let onAction: (HotkeyStateMachine.Action) -> Void
    /// Called after every event so the UI can reflect lock and cleanup state.
    var onStateChange: () -> Void = {}

    init(onAction: @escaping (HotkeyStateMachine.Action) -> Void) {
        self.onAction = onAction
    }

    func start() {
        stop()
        let mask: NSEvent.EventTypeMask = [.flagsChanged, .keyDown]
        if let global = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] event in
            MainActor.assumeIsolated { self?.handle(event) }
        }) {
            monitors.append(global)
        }
        // The global monitor does not see events sent to our own windows.
        if let local = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] event in
            MainActor.assumeIsolated { self?.handle(event) }
            return event
        }) {
            monitors.append(local)
        }
    }

    func stop() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors.removeAll()
    }

    /// Forgets any recording in progress, for when the app could not act on it.
    func reset() {
        machine.reset()
        onStateChange()
    }

    /// Catches a missed release of the trigger key. Key events are not delivered while a
    /// password field has focus, so a recording could otherwise stay open after the key is
    /// up. Only ever reports a release, and only when the system says the modifier is not
    /// held at all. (`CGEventSource.keyState` is not used: it reports modifier keys as up.)
    func releaseTriggerIfModifierIsUp() {
        guard triggerIsDown else { return }
        let held = CGEventSource.flagsState(.combinedSessionState).contains(Preferences.triggerKey.modifierFlag)
        if !held {
            updateTrigger(isDown: false, at: ProcessInfo.processInfo.systemUptime)
        }
    }

    private func updateTrigger(isDown: Bool, at time: TimeInterval) {
        guard isDown != triggerIsDown else { return }
        triggerIsDown = isDown
        send(isDown ? .triggerDown : .triggerUp, at: time)
    }

    private func handle(_ event: NSEvent) {
        let trigger = Preferences.triggerKey
        switch event.type {
        case .flagsChanged:
            // Every flagsChanged event carries the full modifier state, so the trigger is
            // re-read on each one; this recovers from a press or release that was missed.
            updateTrigger(isDown: event.modifierFlags.rawValue & trigger.flagMask != 0, at: event.timestamp)
            if event.keyCode == trigger.keyCode {
                break
            } else if event.keyCode == 56 || event.keyCode == 60 {
                send(.shiftChanged(isDown: event.modifierFlags.contains(.shift)), at: event.timestamp)
            } else if machine.isRecording {
                // Another modifier joined the trigger: it is being used as a shortcut.
                send(.otherKeyDown, at: event.timestamp)
            }
        case .keyDown:
            guard !event.isARepeat else { return }
            send(event.keyCode == 53 ? .escape : .otherKeyDown, at: event.timestamp)
        default:
            break
        }
    }

    private func send(_ event: HotkeyStateMachine.Event, at time: TimeInterval) {
        for action in machine.handle(event, at: time) {
            if action == .scheduleTapTimeout {
                tapGeneration += 1
                let generation = tapGeneration
                DispatchQueue.main.asyncAfter(deadline: .now() + machine.doubleTapWindow) { [weak self] in
                    guard let self, generation == tapGeneration else { return }
                    send(.tapTimeout, at: ProcessInfo.processInfo.systemUptime)
                }
            } else {
                onAction(action)
            }
        }
        onStateChange()
    }
}
