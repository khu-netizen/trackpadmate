import AppKit
import CoreGraphics
import Foundation

public enum MouseButton: String, Codable, CaseIterable {
    case left, middle, right

    public var label: String {
        rawValue.prefix(1).uppercased() + rawValue.dropFirst() + " click"
    }
}

/// Clicks a mouse button where the cursor is, as if on a real mouse. macOS has no trackpad
/// gesture for middle-click, so a bound 3-finger press posts one from here while the click
/// filter swallows the left-click it comes with. Needs Accessibility permission.
public struct MouseClickAction: Action {
    public let button: MouseButton

    public init(button: MouseButton) { self.button = button }

    public static func types(for button: MouseButton) -> (down: CGEventType, up: CGEventType) {
        switch button {
        case .left: return (.leftMouseDown, .leftMouseUp)
        case .middle: return (.otherMouseDown, .otherMouseUp)
        case .right: return (.rightMouseDown, .rightMouseUp)
        }
    }

    public static func cgButton(for button: MouseButton) -> CGMouseButton {
        switch button {
        case .left: return .left
        case .middle: return .center
        case .right: return .right
        }
    }

    public static func buttonNumber(for button: MouseButton) -> Int {
        switch button {
        case .left: return 0
        case .middle: return 2
        case .right: return 1
        }
    }

    /// AppKit counts up from the bottom-left, Quartz down from the top-left.
    public static func quartz(_ appKit: CGPoint, mainHeight: CGFloat) -> CGPoint {
        CGPoint(x: appKit.x, y: mainHeight - appKit.y)
    }

    /// The cursor in Quartz coordinates, for posting at the current position.
    public static func currentPosition() -> CGPoint {
        let height = NSScreen.screens.first?.frame.height ?? 0
        return quartz(NSEvent.mouseLocation, mainHeight: height)
    }

    public func perform() throws {
        let (downType, upType) = Self.types(for: button)
        let source = CGEventSource(stateID: .hidSystemState)
        let position = Self.currentPosition()
        for type in [downType, upType] {
            guard let event = CGEvent(
                mouseEventSource: source, mouseType: type,
                mouseCursorPosition: position, mouseButton: Self.cgButton(for: button)
            ) else { throw ConfigError("Could not create mouse event") }
            event.setIntegerValueField(.mouseEventClickState, value: 1)
            event.setIntegerValueField(.mouseEventButtonNumber, value: Int64(Self.buttonNumber(for: button)))
            event.setIntegerValueField(.eventSourceUserData, value: Keystroke.marker)
            event.post(tap: .cghidEventTap)
        }
    }
}
