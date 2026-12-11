import Testing
@testable import SheptuneCore

@Suite struct HotkeyStateMachineTests {
    typealias Event = HotkeyStateMachine.Event
    typealias Action = HotkeyStateMachine.Action

    /// Feeds timed events and returns every action produced, in order.
    private func run(_ events: [(Event, Double)]) -> [Action] {
        var machine = HotkeyStateMachine()
        return events.flatMap { machine.handle($0.0, at: $0.1) }
    }

    @Test func holdRecordsUntilRelease() {
        #expect(run([(.triggerDown, 0), (.triggerUp, 2)]) == [.start, .stop(cleanup: false)])
    }

    @Test func shiftDuringHoldRequestsCleanup() {
        let actions = run([
            (.triggerDown, 0), (.shiftChanged(isDown: true), 0.5),
            (.shiftChanged(isDown: false), 1), (.triggerUp, 2),
        ])
        #expect(actions == [.start, .stop(cleanup: true)])
    }

    @Test func shiftHeldBeforeTriggerRequestsCleanup() {
        let actions = run([(.shiftChanged(isDown: true), 0), (.triggerDown, 0.1), (.triggerUp, 2)])
        #expect(actions == [.start, .stop(cleanup: true)])
    }

    @Test func singleShortTapIsCancelled() {
        let actions = run([(.triggerDown, 0), (.triggerUp, 0.1), (.tapTimeout, 0.5)])
        #expect(actions == [.start, .scheduleTapTimeout, .cancel])
    }

    @Test func doubleTapLocksUntilNextPress() {
        let actions = run([
            (.triggerDown, 0), (.triggerUp, 0.1),
            (.triggerDown, 0.3), (.triggerUp, 0.4),
            (.tapTimeout, 0.5),  // stale timer from the first tap must be ignored
            (.triggerDown, 10), (.triggerUp, 10.1),
        ])
        #expect(actions == [.start, .scheduleTapTimeout, .stop(cleanup: false)])
    }

    @Test func shiftOnFinishingPressOfLockRequestsCleanup() {
        let actions = run([
            (.triggerDown, 0), (.triggerUp, 0.1), (.triggerDown, 0.3), (.triggerUp, 0.4),
            (.shiftChanged(isDown: true), 9), (.triggerDown, 10),
        ])
        #expect(actions.last == .stop(cleanup: true))
    }

    @Test func escapeCancelsHoldAndLock() {
        #expect(run([(.triggerDown, 0), (.escape, 1), (.triggerUp, 2)]) == [.start, .cancel])
        let locked = run([
            (.triggerDown, 0), (.triggerUp, 0.1), (.triggerDown, 0.3), (.triggerUp, 0.4), (.escape, 5),
        ])
        #expect(locked.last == .cancel)
    }

    @Test func otherKeyCancelsHoldButNotLock() {
        #expect(run([(.triggerDown, 0), (.otherKeyDown, 1), (.triggerUp, 2)]) == [.start, .cancel])
        let locked = run([
            (.triggerDown, 0), (.triggerUp, 0.1), (.triggerDown, 0.3), (.triggerUp, 0.4),
            (.otherKeyDown, 5), (.triggerDown, 10),
        ])
        #expect(locked.last == .stop(cleanup: false))
    }

    @Test func resetKeepsShiftState() {
        var machine = HotkeyStateMachine()
        _ = machine.handle(.shiftChanged(isDown: true), at: 0)
        _ = machine.handle(.triggerDown, at: 0.1)
        machine.reset()
        #expect(!machine.isRecording)
        _ = machine.handle(.triggerDown, at: 1)
        #expect(machine.handle(.triggerUp, at: 3) == [.stop(cleanup: true)])
    }

    @Test func eventsWhileIdleDoNothing() {
        #expect(run([(.triggerUp, 0), (.escape, 1), (.otherKeyDown, 2), (.tapTimeout, 3)]).isEmpty)
    }
}
