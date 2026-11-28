import AppKit
import CoreGraphics
import Foundation

/// Media keys: volume and mute. They travel as system-defined HID events (the volume bezel
/// shows), not keystrokes, so the key action can't send them.
public enum MediaKey: String, Codable, CaseIterable {
    case volumeUp, volumeDown, mute

    public var label: String {
        switch self {
        case .volumeUp: return "Volume up"
        case .volumeDown: return "Volume down"
        case .mute: return "Mute"
        }
    }

    /// NX_KEYTYPE_* from IOKit (ev_keymap.h), spelled out: Swift can't see those macros.
    var nxKeyCode: Int32 {
        switch self {
        case .volumeUp: return 0 // NX_KEYTYPE_SOUND_UP
        case .volumeDown: return 1 // NX_KEYTYPE_SOUND_DOWN
        case .mute: return 7 // NX_KEYTYPE_MUTE
        }
    }

    init?(nxKeyCode: Int32) {
        switch nxKeyCode {
        case 0: self = .volumeUp
        case 1: self = .volumeDown
        case 7: self = .mute
        default: return nil
        }
    }

    /// The pressed key and whether it's the press (not the release), decoded from a
    /// system-defined event. Nil for anything else.
    public static func press(subtype: Int, data1: Int) -> (key: MediaKey, down: Bool)? {
        guard subtype == 8 else { return nil } // NX_SUBTYPE_AUX_CONTROL_BUTTONS
        guard let key = MediaKey(nxKeyCode: Int32((data1 >> 16) & 0xFFFF)) else { return nil }
        switch (data1 >> 8) & 0xFF {
        case 0xA: return (key, true)
        case 0xB: return (key, false)
        default: return nil
        }
    }
}

/// Presses a media key, as if on a real keyboard. Needs Accessibility permission, like keystrokes.
public struct MediaKeyAction: Action {
    public let key: MediaKey

    public init(key: MediaKey) { self.key = key }

    /// The system-defined event's data1: the key code up top, the press state below it.
    static func data1(keyCode: Int32, down: Bool) -> Int {
        (Int(keyCode) << 16) | ((down ? 0xA : 0xB) << 8)
    }

    public func perform() throws {
        for down in [true, false] {
            guard let event = NSEvent.otherEvent(
                with: .systemDefined,
                location: .zero,
                modifierFlags: NSEvent.ModifierFlags(rawValue: UInt(down ? 0xA00 : 0xB00)),
                timestamp: 0,
                windowNumber: 0,
                context: nil,
                subtype: 8, // NX_SUBTYPE_AUX_CONTROL_BUTTONS
                data1: Self.data1(keyCode: key.nxKeyCode, down: down),
                data2: -1
            ), let cgEvent = event.cgEvent else {
                throw ConfigError("Could not create media key event")
            }
            cgEvent.post(tap: .cghidEventTap)
        }
    }
}
