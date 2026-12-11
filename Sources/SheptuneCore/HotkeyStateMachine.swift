import Foundation

/// Turns raw key events for the trigger key into recording actions.
///
/// - Hold the trigger: record while held, insert on release.
/// - Double-tap the trigger: lock recording hands-free; the next press finishes it.
/// - Shift during a hold (or held on the finishing press of a lock) requests cleanup.
/// - Escape cancels. Any other key during a hold also cancels, because the user is
///   then using the trigger as an ordinary modifier (for example Option+E).
public struct HotkeyStateMachine: Sendable {
    public enum Event: Sendable, Equatable {
        case triggerDown
        case triggerUp
        case shiftChanged(isDown: Bool)
        case escape
        case otherKeyDown
        /// Fired by the owner `doubleTapWindow` seconds after a `.scheduleTapTimeout` action.
        case tapTimeout
    }

    public enum Action: Sendable, Equatable {
        case start
        case stop(cleanup: Bool)
        case cancel
        /// The owner must send `.tapTimeout` after `doubleTapWindow` seconds.
        case scheduleTapTimeout
    }

    enum State: Sendable, Equatable {
        case idle
        case holding(since: TimeInterval, cleanup: Bool)
        /// Released after a short tap; still recording while waiting for a second tap.
        case tapPending(cleanup: Bool)
        /// Second tap is down; its release must not stop the recording.
        case lockedAwaitingRelease(cleanup: Bool)
        case locked(cleanup: Bool)
        /// The finishing press of a lock is down; ignore its release.
        case finishing
    }

    /// A press shorter than this counts as a tap, not a hold.
    public var tapMaxDuration: TimeInterval = 0.3
    /// How long after a tap a second tap may arrive to lock recording.
    public var doubleTapWindow: TimeInterval = 0.4

    private(set) var state: State = .idle
    private var shiftIsDown = false

    public init() {}

    public var isRecording: Bool {
        switch state {
        case .idle, .finishing: false
        default: true
        }
    }

    /// Whether the recording in progress will be sent through cleanup when it ends.
    public var cleanupRequested: Bool {
        switch state {
        case .holding(_, let cleanup), .tapPending(let cleanup): cleanup
        case .lockedAwaitingRelease(let cleanup), .locked(let cleanup): cleanup || shiftIsDown
        case .idle, .finishing: false
        }
    }

    /// Whether recording is locked hands-free by a double-tap.
    public var isLocked: Bool {
        switch state {
        case .lockedAwaitingRelease, .locked: true
        default: false
        }
    }

    /// Abandons any recording in progress. Shift is a physical key state, so it is kept.
    public mutating func reset() {
        state = .idle
    }

    public mutating func handle(_ event: Event, at time: TimeInterval) -> [Action] {
        if case .shiftChanged(let isDown) = event {
            shiftIsDown = isDown
            if isDown, case .holding(let since, _) = state {
                state = .holding(since: since, cleanup: true)
            }
            return []
        }

        switch (state, event) {
        case (.idle, .triggerDown):
            state = .holding(since: time, cleanup: shiftIsDown)
            return [.start]

        case (.holding(let since, let cleanup), .triggerUp):
            if time - since < tapMaxDuration {
                state = .tapPending(cleanup: cleanup)
                return [.scheduleTapTimeout]
            }
            state = .idle
            return [.stop(cleanup: cleanup)]

        case (.tapPending(let cleanup), .triggerDown):
            state = .lockedAwaitingRelease(cleanup: cleanup)
            return []

        case (.tapPending, .tapTimeout):
            // A single short tap: too short to be speech.
            state = .idle
            return [.cancel]

        case (.lockedAwaitingRelease(let cleanup), .triggerUp):
            state = .locked(cleanup: cleanup)
            return []

        case (.locked(let cleanup), .triggerDown):
            state = .finishing
            return [.stop(cleanup: cleanup || shiftIsDown)]

        case (.finishing, .triggerUp):
            state = .idle
            return []

        case (.holding, .escape), (.tapPending, .escape),
             (.lockedAwaitingRelease, .escape), (.locked, .escape),
             (.holding, .otherKeyDown):
            state = .idle
            return [.cancel]

        default:
            return []
        }
    }
}
