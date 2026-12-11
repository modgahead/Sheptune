import Foundation
import Testing
@testable import SheptuneCore

@Suite struct CleanerTests {
    /// Writes an executable shell script standing in for the `claude` CLI.
    func fakeCLI(_ body: String) throws -> String {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("fake-claude-\(UUID().uuidString).sh")
        try "#!/bin/sh\n\(body)\n".write(to: url, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        return url.path
    }

    @Test func returnsTrimmedOutputAndSendsWrappedTranscript() async throws {
        let received = FileManager.default.temporaryDirectory
            .appendingPathComponent("fake-claude-stdin-\(UUID().uuidString).txt")
        let cli = try fakeCLI(#"cat > '\#(received.path)'; printf '  Hello there.\n\n'"#)
        let result = try await Cleaner(executablePath: cli).clean("hello there")
        #expect(result == "Hello there.")
        #expect(try String(contentsOf: received, encoding: .utf8) == "<transcript>hello there</transcript>")
    }

    @Test func echoedWrapperIsRemoved() async throws {
        let cli = try fakeCLI("cat >/dev/null; echo '<transcript>Clean text.</transcript>'")
        #expect(try await Cleaner(executablePath: cli).clean("x") == "Clean text.")
    }

    @Test func loneOpeningTagIsRemoved() async throws {
        let cli = try fakeCLI("cat >/dev/null; echo '<transcript>Clean text.'")
        #expect(try await Cleaner(executablePath: cli).clean("x") == "Clean text.")
    }

    @Test func leadingCleanedLabelIsRemoved() {
        #expect(Cleaner.stripWrapper("Cleaned: Can you check it?") == "Can you check it?")
        #expect(Cleaner.stripWrapper("It is cleaned: yes.") == "It is cleaned: yes.")
    }

    @Test func replyOfOnlyTagsThrowsEmptyOutput() async throws {
        let cli = try fakeCLI("cat >/dev/null; echo '<transcript></transcript>'")
        await #expect(throws: Cleaner.Failure.emptyOutput) {
            try await Cleaner(executablePath: cli).clean("x")
        }
    }

    @Test func stderrNoiseIsNotPartOfTheResult() async throws {
        let cli = try fakeCLI("cat >/dev/null; echo 'Warning: sign-in ends soon' >&2; echo Clean.")
        #expect(try await Cleaner(executablePath: cli).clean("x") == "Clean.")
    }

    @Test func nonZeroExitThrowsWithMessage() async throws {
        let cli = try fakeCLI("cat >/dev/null; echo 'not signed in' >&2; exit 3")
        await #expect(throws: Cleaner.Failure.failed(exitCode: 3, message: "not signed in")) {
            try await Cleaner(executablePath: cli).clean("x")
        }
    }

    @Test func slowCallTimesOut() async throws {
        let cli = try fakeCLI("cat >/dev/null; sleep 5; echo late")
        await #expect(throws: Cleaner.Failure.timedOut) {
            try await Cleaner(executablePath: cli, timeout: 0.3).clean("x")
        }
    }

    @Test func emptyOutputThrows() async throws {
        let cli = try fakeCLI("cat >/dev/null")
        await #expect(throws: Cleaner.Failure.emptyOutput) {
            try await Cleaner(executablePath: cli).clean("x")
        }
    }

    @Test func missingExecutableThrows() async {
        await #expect(throws: Cleaner.Failure.executableMissing("/nonexistent/claude")) {
            try await Cleaner(executablePath: "/nonexistent/claude").clean("x")
        }
    }
}

extension CleanerTests {
    /// A CLI that ignores the polite stop signal must not keep the caller waiting.
    @Test func timeoutReturnsEvenIfProcessIgnoresTerminate() async throws {
        let cli = try fakeCLI("trap '' TERM; cat >/dev/null; sleep 5; echo late")
        let started = Date()
        await #expect(throws: Cleaner.Failure.timedOut) {
            try await Cleaner(executablePath: cli, timeout: 0.3).clean("x")
        }
        #expect(Date().timeIntervalSince(started) < 1)
    }

    /// More stderr than a pipe holds must not stall the call.
    @Test func largeStderrDoesNotBlock() async throws {
        let cli = try fakeCLI("cat >/dev/null; head -c 300000 /dev/zero | tr '\\0' 'e' >&2; echo Clean.")
        #expect(try await Cleaner(executablePath: cli, timeout: 5).clean("x") == "Clean.")
    }
}
