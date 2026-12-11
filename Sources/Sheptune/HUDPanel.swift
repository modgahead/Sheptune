import AppKit
import SwiftUI

/// A small floating pill that shows dictation state without ever taking keyboard focus,
/// so the text field the user is dictating into stays active.
@MainActor
final class HUDPanel {
    private let panel: NSPanel
    private static let size = NSSize(width: 360, height: 72)
    private static let bottomMargin: CGFloat = 56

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
        panel.alphaValue = 0
        panel.contentView = NSHostingView(rootView: HUDView(controller: controller))
    }

    func show() {
        // Follow the screen the user is working on.
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
        if let area = screen?.visibleFrame {
            panel.setFrameOrigin(NSPoint(
                x: area.midX - Self.size.width / 2,
                y: area.minY + Self.bottomMargin))
        }
        panel.orderFrontRegardless()
        fade(to: 1)
    }

    func hide() {
        fade(to: 0) { [panel] in
            if panel.alphaValue == 0 { panel.orderOut(nil) }
        }
    }

    private func fade(to alpha: CGFloat, completion: (() -> Void)? = nil) {
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            panel.alphaValue = alpha
            completion?()
            return
        }
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.18
            panel.animator().alphaValue = alpha
        }, completionHandler: completion)
    }
}

struct HUDView: View {
    let controller: AppController
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        content
            .font(.callout.weight(.medium))
            .foregroundStyle(.primary)
            .padding(.horizontal, 16)
            .frame(height: 40)
            .modifier(PillBackground(solid: reduceTransparency))
            .animation(reduceMotion ? nil : .snappy(duration: 0.2), value: controller.phase)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder private var content: some View {
        switch controller.phase {
        case .idle:
            EmptyView()
        case .listening:
            HStack(spacing: 10) {
                Image(systemName: "mic.fill").foregroundStyle(.red)
                LevelMeter(levels: controller.levels, animated: !reduceMotion)
                if controller.isLocked {
                    Label("Locked", systemImage: "lock.fill").labelStyle(.iconOnly)
                        .foregroundStyle(.secondary)
                }
                if controller.cleanupArmed {
                    Image(systemName: "sparkles").foregroundStyle(.tint)
                }
            }
        case .transcribing:
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Transcribing")
            }
        case .polishing:
            HStack(spacing: 8) {
                Image(systemName: "sparkles")
                    .foregroundStyle(.tint)
                    .symbolEffect(.pulse, isActive: !reduceMotion)
                Text("Polishing")
            }
        case .notice(let message, let isError):
            HStack(spacing: 8) {
                Image(systemName: isError ? "exclamationmark.triangle.fill" : "info.circle.fill")
                    .foregroundStyle(isError ? .yellow : .secondary)
                Text(message).lineLimit(1)
            }
        }
    }
}

private struct PillBackground: ViewModifier {
    let solid: Bool

    func body(content: Content) -> some View {
        if solid {
            content
                .background(Color(nsColor: .windowBackgroundColor), in: .capsule)
                .overlay(Capsule().strokeBorder(Color(nsColor: .separatorColor)))
        } else {
            content.glassEffect(.regular, in: .capsule)
        }
    }
}

private struct LevelMeter: View {
    let levels: [Float]
    let animated: Bool

    var body: some View {
        HStack(spacing: 3) {
            ForEach(levels.indices, id: \.self) { index in
                Capsule()
                    .fill(.primary)
                    .frame(width: 3, height: 4 + CGFloat(levels[index]) * 18)
            }
        }
        .frame(height: 22)
        .animation(animated ? .linear(duration: 0.08) : nil, value: levels)
        .accessibilityHidden(true)
    }
}
