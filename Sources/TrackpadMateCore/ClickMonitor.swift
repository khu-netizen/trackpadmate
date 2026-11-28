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

/// Decides which clicks to swallow. A bound finger-press replaces the native click it comes
/// with, so that click drops and the bound action (e.g. middle-click) posts instead. A click
/// is only ever swallowed while its own press is bound: anything else passes untouched.
public struct ClickFilter {
    /// A dropped press's own release and drags still drop, even if the press stopped
    /// counting as bound halfway through (a finger lifted early changes the count).
    private var swallowing = false

    public init() {}

    /// True when the event should be dropped. `pressBound` says whether a press with the
    /// fingers now down is bound (with the modifiers now held, where it isn't excluded).
    public mutating func shouldDrop(type: CGEventType, pressBound: Bool) -> Bool {
        switch type {
        case .leftMouseDown:
            if pressBound {
                swallowing = true
                return true
            }
            return false
        case .leftMouseUp, .leftMouseDragged:
            if swallowing {
                if type == .leftMouseUp { swallowing = false }
                return true
            }
            return false
        default:
            // Right and middle clicks always pass: the system right-click is never touched.
            return false
        }
    }
}

/// Observation and filtering over one event tap, decided per event. Pure: the monitor feeds
/// it real events, the tests feed it scripted ones.
public struct ClickStream {
    public var state = ClickState()
    public var filter = ClickFilter()
    /// False observes only (the probe): nothing ever drops.
    public var filtering = false

    public init() {}

    /// Feeds one click event seen at `time`, returning whether to drop it. Observation
    /// always runs first, so a dropped press still reads as a press: with separate taps the
    /// filter would swallow the click before the monitor ever saw it.
    public mutating func decide(type: CGEventType, buttonNumber: Int, pressBound: Bool, at time: TimeInterval) -> Bool {
        state.event(type: type, buttonNumber: buttonNumber, at: time)
        guard filtering else { return false }
        return filter.shouldDrop(type: type, pressBound: pressBound)
    }
}

/// Watches physical button presses through a session event tap, and optionally swallows the
/// native click behind a bound press. One tap does both, so observation always sees every
/// event, dropped or not. Needs the same Accessibility permission trackpadmate already uses.
public final class ClickMonitor {
    private var stream = ClickStream()
    private let lock = NSLock()
    private var tap: CFMachPort?
    /// Called for every click event with its button number and whether any button is held after it.
    public var onEvent: ((_ type: CGEventType, _ button: Int, _ pressed: Bool) -> Void)?
    /// Set both to swallow replaced clicks; unset observes only. Read per event, so the
    /// engine can be wired up after this monitor starts.
    public var fingers: (() -> Int)?
    public var isPressBound: ((Int) -> Bool)?
    /// Called for every left-button event with what the filter saw and decided (used by `--debug`).
    public var onClick: ((_ fingers: Int, _ type: CGEventType, _ dropped: Bool) -> Void)?

    public init() {}

    /// The arrival clock shared with the touch frames' arrivals.
    public static func now() -> TimeInterval { ProcessInfo.processInfo.systemUptime }

    /// True while any button is held (thread-safe).
    public var pressed: Bool {
        lock.lock(); defer { lock.unlock() }
        return stream.state.pressed
    }

    /// Every finished hold so far, oldest first (thread-safe).
    public var holds: [ClickState.Hold] {
        lock.lock(); defer { lock.unlock() }
        return stream.state.holds
    }

    /// True when the button was down at any point of `start...end` (thread-safe).
    public func downDuring(_ start: TimeInterval, _ end: TimeInterval, grace: TimeInterval = 0) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return stream.state.downDuring(start, end, grace: grace)
    }

    /// Installs the tap on the main run loop. Returns false if macOS refuses it.
    public func start() -> Bool {
        var mask = CGEventMask(0)
        for type in [
            CGEventType.leftMouseDown, .leftMouseUp, .leftMouseDragged,
            .rightMouseDown, .rightMouseUp, .otherMouseDown, .otherMouseUp,
        ] as [CGEventType] {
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
        let isLeft: Bool
        switch type {
        case .leftMouseDown, .leftMouseUp, .leftMouseDragged: button = 0; isLeft = true
        case .rightMouseDown, .rightMouseUp: button = 1; isLeft = false
        case .otherMouseDown, .otherMouseUp:
            button = Int(event.getIntegerValueField(.mouseEventButtonNumber)); isLeft = false
        default: return Unmanaged.passUnretained(event)
        }
        // Asked outside the lock: the engine answers with its own.
        let n = fingers?() ?? 0
        let pressBound = isLeft && (isPressBound?(n) ?? false)
        lock.lock()
        stream.filtering = fingers != nil && isPressBound != nil
        let drop = stream.decide(type: type, buttonNumber: button, pressBound: pressBound, at: Self.now())
        let pressed = stream.state.pressed
        lock.unlock()
        onEvent?(type, button, pressed)
        if isLeft { onClick?(n, type, drop) }
        return drop ? nil : Unmanaged.passUnretained(event)
    }
}
