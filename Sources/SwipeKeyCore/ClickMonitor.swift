import CoreGraphics
import Foundation

/// The trackpad button's state over time, in arrival-time seconds on one monotonic clock.
/// Touch frames alone can't see the button, so a touch with the button down during it is a
/// press and one without is a light tap. Pure: the event tap feeds it real events, the tests
/// feed it scripted ones.
public struct ClickState {
    /// One span the button was held, both ends inclusive.
    public struct Hold: Equatable {
        public var down: TimeInterval
        public var up: TimeInterval
        public init(down: TimeInterval, up: TimeInterval) { self.down = down; self.up = up }
    }

    /// Button numbers held right now (0 left, 1 right, 2 middle, ...).
    private var downButtons: Set<Int> = []
    private var openDown: TimeInterval?
    public private(set) var holds: [Hold] = []

    public init() {}

    /// True while any button is held.
    public var pressed: Bool { !downButtons.isEmpty }

    /// Feeds one click event seen at `time`. Every call must use the same clock.
    public mutating func event(type: CGEventType, buttonNumber: Int, at time: TimeInterval) {
        switch type {
        case .leftMouseDown: downButtons.insert(0)
        case .leftMouseUp: downButtons.remove(0)
        case .rightMouseDown: downButtons.insert(1)
        case .rightMouseUp: downButtons.remove(1)
        case .otherMouseDown: downButtons.insert(buttonNumber)
        case .otherMouseUp: downButtons.remove(buttonNumber)
        default: return
        }
        // One hold from the first button down to the last button up.
        if pressed {
            if openDown == nil { openDown = time }
        } else if let down = openDown {
            holds.append(Hold(down: down, up: time))
            openDown = nil
        }
    }

    /// True when the button was down at any point of `start...end`, widened by `grace` on
    /// both sides for the arrival skew between the touch and click streams.
    public func downDuring(_ start: TimeInterval, _ end: TimeInterval, grace: TimeInterval = 0) -> Bool {
        let lo = start - grace, hi = end + grace
        if let open = openDown, open <= hi { return true }
        return holds.contains { $0.down <= hi && $0.up >= lo }
    }
}

/// Watches physical button presses through a session event tap. Observes only: every event
/// passes through untouched. Needs the same Accessibility permission trackpadmate already uses.
public final class ClickMonitor {
    private var state = ClickState()
    private let lock = NSLock()
    private var tap: CFMachPort?
    /// Called for every click event with its button number and whether any button is held after it.
    public var onEvent: ((_ type: CGEventType, _ button: Int, _ pressed: Bool) -> Void)?

    public init() {}

    /// The arrival clock shared with the touch frames' arrivals.
    public static func now() -> TimeInterval { ProcessInfo.processInfo.systemUptime }

    /// True while any button is held (thread-safe).
    public var pressed: Bool {
        lock.lock(); defer { lock.unlock() }
        return state.pressed
    }

    /// Every finished hold so far, oldest first (thread-safe).
    public var holds: [ClickState.Hold] {
        lock.lock(); defer { lock.unlock() }
        return state.holds
    }

    /// True when the button was down at any point of `start...end` (thread-safe).
    public func downDuring(_ start: TimeInterval, _ end: TimeInterval, grace: TimeInterval = 0) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return state.downDuring(start, end, grace: grace)
    }

    /// Installs the tap on the main run loop. Returns false if macOS refuses it.
    public func start() -> Bool {
        var mask = CGEventMask(0)
        for type in [CGEventType.leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp, .otherMouseDown, .otherMouseUp] as [CGEventType] {
            mask |= CGEventMask(1 << type.rawValue)
        }
        let me = Unmanaged.passUnretained(self).toOpaque()
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: mask,
            callback: { _, type, event, refcon in
                Unmanaged<ClickMonitor>.fromOpaque(refcon!).takeUnretainedValue().handle(type, event)
            },
            userInfo: me
        ) else { return false }
        self.tap = tap
        CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        return true
    }

    private func handle(_ type: CGEventType, _ event: CGEvent) -> Unmanaged<CGEvent>? {
        // macOS disables a tap that is too slow or after secure input; turn it back on.
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return Unmanaged.passUnretained(event)
        }
        let button: Int
        switch type {
        case .leftMouseDown, .leftMouseUp: button = 0
        case .rightMouseDown, .rightMouseUp: button = 1
        case .otherMouseDown, .otherMouseUp: button = Int(event.getIntegerValueField(.mouseEventButtonNumber))
        default: return Unmanaged.passUnretained(event)
        }
        lock.lock()
        state.event(type: type, buttonNumber: button, at: Self.now())
        let pressed = state.pressed
        lock.unlock()
        onEvent?(type, button, pressed)
        return Unmanaged.passUnretained(event)
    }
}
