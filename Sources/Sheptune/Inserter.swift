import AppKit
import Carbon.HIToolbox

/// Types text into the frontmost app by pasting it, then puts the clipboard back.
@MainActor
enum Inserter {
    enum Outcome: Equatable {
        case pasted
        /// The text could not be pasted and was left on the clipboard instead.
        case copiedOnly(reason: String)
    }

    static func insert(_ text: String) -> Outcome {
        let pasteboard = NSPasteboard.general

        guard AXIsProcessTrusted() else {
            copy(text, to: pasteboard, transient: false)
            return .copiedOnly(reason: "Accessibility is off. Copied; press ⌘V")
        }
        // While a password field is focused macOS blocks synthetic keystrokes.
        guard !IsSecureEventInputEnabled() else {
            copy(text, to: pasteboard, transient: false)
            return .copiedOnly(reason: "Secure field. Copied; press ⌘V")
        }

        let saved = snapshot(of: pasteboard)
        copy(text, to: pasteboard, transient: true)
        let ourChange = pasteboard.changeCount
        postPaste()

        // Give the target app time to read the clipboard before restoring it.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            guard pasteboard.changeCount == ourChange else { return }  // user copied something else
            pasteboard.clearContents()
            if !saved.isEmpty { pasteboard.writeObjects(saved) }
        }
        return .pasted
    }

    static func copy(_ text: String, to pasteboard: NSPasteboard = .general, transient: Bool) {
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        if transient {
            // nspasteboard.org convention: clipboard managers skip entries carrying this type.
            pasteboard.setData(Data(), forType: NSPasteboard.PasteboardType("org.nspasteboard.TransientType"))
        }
    }

    private static func snapshot(of pasteboard: NSPasteboard) -> [NSPasteboardItem] {
        (pasteboard.pasteboardItems ?? []).map { item in
            let copy = NSPasteboardItem()
            for type in item.types {
                if let data = item.data(forType: type) { copy.setData(data, forType: type) }
            }
            return copy
        }
    }

    private static func postPaste() {
        let source = CGEventSource(stateID: .combinedSessionState)
        let keyV = CGKeyCode(kVK_ANSI_V)
        for keyDown in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: keyV, keyDown: keyDown)
            // Explicit flags so a still-held Shift or Option does not change the shortcut.
            event?.flags = .maskCommand
            event?.post(tap: .cghidEventTap)
        }
    }
}
