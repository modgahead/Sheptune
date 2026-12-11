import AppKit
import ApplicationServices
import SwiftUI

/// A small badge beside the text cursor while a dictation is in progress, so the user sees
/// where the text will go. Falls back to the mouse pointer when the focused app does not
/// report where its text cursor is (common in browsers and Electron apps).
@MainActor
final class CursorIndicator {
    private let panel: NSPanel
    private static let size = NSSize(width: 44, height: 28)
    private static let gap: CGFloat = 4
    /// Keeps a slow or hung app from stalling the start of a recording.
    private static let axTimeout: Float = 0.15

    init(controller: AppController) {
        panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: Self.size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .statusBar
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.contentView = NSHostingView(rootView: CursorIndicatorView(controller: controller))
    }

    /// Places the badge at the cursor the first time it is shown for a dictation; later
    /// phases of the same dictation keep it where it is.
    func show() {
        guard !panel.isVisible else { return }
        panel.setFrameOrigin(Self.origin())
        panel.orderFrontRegardless()
    }

    func hide() {
        panel.orderOut(nil)
    }

    private static func origin() -> NSPoint {
        if let caret = caretRect() {
            var x = caret.maxX + gap
            let point = NSPoint(x: caret.midX, y: caret.midY)
            if let screen = NSScreen.screens.first(where: { $0.frame.contains(point) }),
               x + size.width > screen.visibleFrame.maxX {
                x = caret.minX - gap - size.width
            }
            return NSPoint(x: x, y: caret.midY - size.height / 2)
        }
        let mouse = NSEvent.mouseLocation
        return NSPoint(x: mouse.x + 12, y: mouse.y - 12 - size.height)
    }

    /// The text cursor of the focused element, in AppKit screen coordinates, or nil when the
    /// app does not report it.
    private static func caretRect() -> NSRect? {
        guard let focused = focusedElement() else { return nil }
        AXUIElementSetMessagingTimeout(focused, axTimeout)
        return rangeCaret(in: focused) ?? markerCaret(in: focused)
            ?? fieldStart(of: focused) ?? terminalPrompt(of: focused)
    }

    /// The cursor measured through the plain text range, which native apps support.
    private static func rangeCaret(in element: AXUIElement) -> NSRect? {
        guard let rangeValue = copy(kAXSelectedTextRangeAttribute, of: element),
              CFGetTypeID(rangeValue) == AXValueGetTypeID()
        else { return nil }
        var selection = CFRange()
        guard AXValueGetValue(rangeValue as! AXValue, .cfRange, &selection) else { return nil }

        // Many apps give no bounds for an empty range, so measure the character before the
        // cursor (its right edge) or after it (its left edge) instead.
        let caret = selection.location + selection.length
        let probes: [(range: CFRange, rightEdge: Bool)] = [
            (CFRange(location: caret, length: 0), false),
            (CFRange(location: caret - 1, length: 1), true),
            (CFRange(location: caret, length: 1), false),
        ]
        for probe in probes where probe.range.location >= 0 {
            var range = probe.range
            guard let parameter = AXValueCreate(.cfRange, &range) else { continue }
            guard var rect = bounds(kAXBoundsForRangeParameterizedAttribute, parameter, in: element)
            else { continue }
            if probe.rightEdge { rect.origin.x = rect.maxX }
            if let usable = onScreen(rect) { return usable }
        }
        return nil
    }

    /// The cursor measured through text markers. Chromium and Electron do not measure text
    /// fields through the plain range (they answer with a rectangle at the screen's edge),
    /// but they do through markers.
    private static func markerCaret(in element: AXUIElement) -> NSRect? {
        guard let markers = copy("AXSelectedTextMarkerRange", of: element) else { return nil }
        guard let found = bounds("AXBoundsForTextMarkerRange", markers, in: element) else { return nil }
        // The selection can span text; the cursor is at its end, on its last line.
        let line = min(found.height, 24)
        return onScreen(CGRect(x: found.maxX, y: found.maxY - line, width: 0, height: line))
    }

    /// The left edge of the focused text field, when the app reports no cursor at all.
    /// Closer to where the text goes than the mouse pointer is. Large elements, such as a
    /// whole web page, are skipped: their corner says nothing about the cursor.
    private static func fieldStart(of element: AXUIElement) -> NSRect? {
        guard let field = frame(of: element), field.height <= 200 else { return nil }
        // The first line of the field.
        return onScreen(CGRect(x: field.minX + 4, y: field.minY, width: 0, height: min(field.height, 36)))
    }

    /// Terminals whose text is drawn by the app itself expose only the whole pane, with no
    /// cursor. Their command line and prompt editor (Warp's Rich Input among them) sit at
    /// the bottom of the pane, so the badge goes to its lower left corner.
    private static let terminals: Set<String> = [
        "dev.warp.Warp-Stable", "dev.warp.Warp-Preview",
        "com.apple.Terminal", "com.googlecode.iterm2", "com.mitchellh.ghostty",
    ]

    private static func terminalPrompt(of element: AXUIElement) -> NSRect? {
        guard let bundleID = NSWorkspace.shared.frontmostApplication?.bundleIdentifier,
              terminals.contains(bundleID),
              let pane = frame(of: element)
        else { return nil }
        return onScreen(CGRect(x: pane.minX + 12, y: pane.maxY - 40, width: 0, height: 24))
    }

    /// The element's frame in accessibility coordinates.
    private static func frame(of element: AXUIElement) -> CGRect? {
        guard let positionValue = copy(kAXPositionAttribute, of: element),
              let sizeValue = copy(kAXSizeAttribute, of: element),
              CFGetTypeID(positionValue) == AXValueGetTypeID(),
              CFGetTypeID(sizeValue) == AXValueGetTypeID()
        else { return nil }
        var position = CGPoint.zero, size = CGSize.zero
        guard AXValueGetValue(positionValue as! AXValue, .cgPoint, &position),
              AXValueGetValue(sizeValue as! AXValue, .cgSize, &size),
              size.height > 0
        else { return nil }
        return CGRect(origin: position, size: size)
    }

    /// Accepts a rectangle in accessibility coordinates only if it is a real place on a
    /// screen, and returns it as a zero-width caret in AppKit coordinates.
    private static func onScreen(_ rect: CGRect) -> NSRect? {
        guard rect.height > 0, rect.origin != .zero else { return nil }
        var flipped = toAppKit(rect)
        flipped.size.width = 0
        let center = NSPoint(x: flipped.midX, y: flipped.midY)
        return NSScreen.screens.contains(where: { $0.frame.contains(center) }) ? flipped : nil
    }

    /// The focused element of the frontmost app. Asked of the app itself first: the
    /// system-wide element often fails to answer for it.
    private static func focusedElement() -> AXUIElement? {
        var candidates: [AXUIElement] = []
        if let app = NSWorkspace.shared.frontmostApplication {
            let element = AXUIElementCreateApplication(app.processIdentifier)
            enableManualAccessibility(element, pid: app.processIdentifier)
            candidates.append(element)
        }
        candidates.append(AXUIElementCreateSystemWide())
        for element in candidates {
            AXUIElementSetMessagingTimeout(element, axTimeout)
            if let value = copy(kAXFocusedUIElementAttribute, of: element),
               CFGetTypeID(value) == AXUIElementGetTypeID() {
                return (value as! AXUIElement)
            }
        }
        return nil
    }

    /// Processes already asked to turn on their accessibility tree.
    private static var manualAccessibilityPIDs: Set<pid_t> = []

    /// Electron and Chromium apps report the text cursor only once something asks them to
    /// build their full accessibility tree. Asked once per process; apps that do not know
    /// the attribute ignore it.
    private static func enableManualAccessibility(_ app: AXUIElement, pid: pid_t) {
        guard manualAccessibilityPIDs.insert(pid).inserted else { return }
        AXUIElementSetAttributeValue(app, "AXManualAccessibility" as CFString, kCFBooleanTrue)
    }

    private static func copy(_ attribute: String, of element: AXUIElement) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else {
            return nil
        }
        return value
    }

    private static func bounds(_ attribute: String, _ parameter: CFTypeRef, in element: AXUIElement) -> CGRect? {
        var value: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(
                element, attribute as CFString, parameter, &value) == .success,
              let value, CFGetTypeID(value) == AXValueGetTypeID()
        else { return nil }
        var rect = CGRect.zero
        return AXValueGetValue(value as! AXValue, .cgRect, &rect) ? rect : nil
    }

    /// Accessibility uses a top-left origin on the primary screen; AppKit uses bottom-left.
    private static func toAppKit(_ rect: CGRect) -> NSRect {
        let primaryHeight = NSScreen.screens.first?.frame.maxY ?? 0
        return NSRect(x: rect.minX, y: primaryHeight - rect.maxY, width: rect.width, height: rect.height)
    }
}

private struct CursorIndicatorView: View {
    let controller: AppController
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        content
            .frame(width: 36, height: 22)
            .modifier(PillBackground(solid: reduceTransparency))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityHidden(true)
    }

    @ViewBuilder private var content: some View {
        switch controller.phase {
        case .listening:
            let recent = Array(controller.levels.suffix(4))
            HStack(spacing: 2) {
                ForEach(recent.indices, id: \.self) { index in
                    Capsule()
                        .fill(.red)
                        .frame(width: 3, height: 3 + CGFloat(recent[index]) * 12)
                }
            }
            .animation(reduceMotion ? nil : .linear(duration: 0.08), value: recent)
        case .transcribing:
            ProgressView().controlSize(.mini)
        case .polishing:
            Image(systemName: "sparkles")
                .font(.caption)
                .foregroundStyle(.tint)
                .symbolEffect(.pulse, isActive: !reduceMotion)
        case .idle, .notice:
            EmptyView()
        }
    }
}
