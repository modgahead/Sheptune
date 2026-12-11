import CoreGraphics
import Foundation
import SheptuneCore

/// The key that starts dictation while held.
enum TriggerKey: String, CaseIterable, Identifiable {
    case rightOption, rightCommand, rightControl, fn

    var id: String { rawValue }

    var title: String {
        switch self {
        case .rightOption: "Right Option (⌥)"
        case .rightCommand: "Right Command (⌘)"
        case .rightControl: "Right Control (⌃)"
        case .fn: "Fn / Globe"
        }
    }

    var shortTitle: String {
        switch self {
        case .rightOption: "Right Option"
        case .rightCommand: "Right Command"
        case .rightControl: "Right Control"
        case .fn: "Fn"
        }
    }

    var keyCode: UInt16 {
        switch self {
        case .rightOption: 61
        case .rightCommand: 54
        case .rightControl: 62
        case .fn: 63
        }
    }

    /// The modifier this key belongs to, left or right. If it is not held, this key is up.
    var modifierFlag: CGEventFlags {
        switch self {
        case .rightOption: .maskAlternate
        case .rightCommand: .maskCommand
        case .rightControl: .maskControl
        case .fn: .maskSecondaryFn
        }
    }

    /// Bit in the event's raw modifier flags that is set while this exact key is down.
    /// The right-hand keys use the device-dependent bits from IOLLEvent.h.
    var flagMask: UInt {
        switch self {
        case .rightOption: 0x40
        case .rightCommand: 0x10
        case .rightControl: 0x2000
        case .fn: 0x80_0000
        }
    }
}

enum DictationLanguage: String, CaseIterable, Identifiable {
    case auto, en, uk

    var id: String { rawValue }

    var title: String {
        switch self {
        case .auto: "Detect automatically"
        case .en: "English"
        case .uk: "Ukrainian"
        }
    }

    /// Whisper language code, or nil to detect.
    var code: String? { self == .auto ? nil : rawValue }
}

/// UserDefaults keys, shared by `@AppStorage` in the views and direct reads elsewhere.
enum PrefKey {
    static let triggerKey = "triggerKey"
    static let language = "language"
    static let vocabulary = "vocabulary"
    static let cleanupEnabled = "cleanupEnabled"
    static let cleanupPrompt = "cleanupPrompt"
    static let claudePath = "claudePath"
    static let playSounds = "playSounds"
    static let keepHistory = "keepHistory"
    static let onboardingDone = "onboardingDone"
}

enum Preferences {
    static let modelName = "large-v3-v20240930_turbo"

    static func registerDefaults() {
        UserDefaults.standard.register(defaults: [
            PrefKey.triggerKey: TriggerKey.rightOption.rawValue,
            PrefKey.language: DictationLanguage.auto.rawValue,
            PrefKey.vocabulary: "",
            PrefKey.cleanupEnabled: true,
            PrefKey.cleanupPrompt: Cleaner.defaultPrompt,
            PrefKey.claudePath: Cleaner.defaultExecutablePath,
            PrefKey.playSounds: false,
            PrefKey.keepHistory: true,
            PrefKey.onboardingDone: false,
        ])
    }

    private static var defaults: UserDefaults { .standard }

    static var triggerKey: TriggerKey {
        TriggerKey(rawValue: defaults.string(forKey: PrefKey.triggerKey) ?? "") ?? .rightOption
    }
    static var language: DictationLanguage {
        DictationLanguage(rawValue: defaults.string(forKey: PrefKey.language) ?? "") ?? .auto
    }
    static var vocabulary: String { defaults.string(forKey: PrefKey.vocabulary) ?? "" }
    static var cleanupEnabled: Bool { defaults.bool(forKey: PrefKey.cleanupEnabled) }
    static var playSounds: Bool { defaults.bool(forKey: PrefKey.playSounds) }
    static var keepHistory: Bool { defaults.bool(forKey: PrefKey.keepHistory) }

    static var cleaner: Cleaner {
        Cleaner(
            executablePath: defaults.string(forKey: PrefKey.claudePath) ?? Cleaner.defaultExecutablePath,
            prompt: defaults.string(forKey: PrefKey.cleanupPrompt) ?? Cleaner.defaultPrompt)
    }

    static var supportDirectory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Sheptune", isDirectory: true)
    }
}
