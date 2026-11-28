import CoreGraphics
import Foundation

/// A gesture plus the keyboard modifiers held while it happened.
public struct Trigger: Hashable, CustomStringConvertible {
    /// The modifiers a binding can require. Fn is left out: macOS sets it for arrow and function keys too.
    public static let holdableModifiers: CGEventFlags = [.maskCommand, .maskShift, .maskAlternate, .maskControl]

    public let gesture: Gesture
    private let heldRaw: UInt64
    public let zone: TrackpadZone

    public var held: CGEventFlags { CGEventFlags(rawValue: heldRaw) }

    public init(gesture: Gesture, held: CGEventFlags, zone: TrackpadZone = .anywhere) {
        self.gesture = gesture
        self.heldRaw = held.intersection(Self.holdableModifiers).rawValue
        self.zone = zone
    }

    public var description: String {
        let names: [(CGEventFlags, String)] = [(.maskControl, "control"), (.maskAlternate, "option"), (.maskShift, "shift"), (.maskCommand, "cmd")]
        let modifiers = names.filter { held.contains($0.0) }.map(\.1)
        let base = modifiers.isEmpty ? gesture.description : "\(modifiers.joined(separator: "+")) + \(gesture)"
        return zone == .anywhere ? base : "\(base) in \(zone)"
    }
}

/// Routes touch frames to per-device recognizers and runs the actions bound to the gestures they emit.
public final class Engine {
    private var actions: [Trigger: [Action]]
    private var boundGestures: Set<Trigger>
    private var makeRecognizers: () -> [GestureRecognizer]
    private let heldModifiers: () -> CGEventFlags
    /// Reports the physical button right now, or nil when the click monitor couldn't start:
    /// without it no tap recognizer runs, so presses are never misread as light taps.
    public let buttonPressed: (() -> Bool)?
    /// What counts as a corner or an edge, from the config: the settings test view matches it.
    public private(set) var zoneSizes: TrackpadZoneSizes
    private var recognizersByDevice: [UInt: [GestureRecognizer]] = [:]
    private var fingersByDevice: [UInt: Int] = [:]
    private var enabled = true
    private var captureHandler: ((TouchFrame) -> Void)?
    private let lock = NSLock()

    /// Fingers currently pressed on the busiest trackpad (thread-safe). Zero while paused,
    /// so scrolling is never blocked then.
    public var activeFingers: Int {
        lock.lock(); defer { lock.unlock() }
        return enabled ? fingersByDevice.values.max() ?? 0 : 0
    }

    /// False pauses trackpadmate: no gesture fires and no scroll is blocked (thread-safe).
    public var isEnabled: Bool {
        get { lock.lock(); defer { lock.unlock() }; return enabled }
        set {
            lock.lock(); defer { lock.unlock() }
            enabled = newValue
            // Gestures in progress start over on resume instead of firing halfway through.
            recognizersByDevice = [:]
        }
    }

    /// While set, every frame goes to this handler instead of the recognizers, so no action runs:
    /// the settings window records and tests gestures with it. Called on a MultitouchSupport
    /// thread. Thread-safe.
    public var capture: ((TouchFrame) -> Void)? {
        get { lock.lock(); defer { lock.unlock() }; return captureHandler }
        set {
            lock.lock(); defer { lock.unlock() }
            captureHandler = newValue
            recognizersByDevice = [:]
        }
    }

    /// Whether the named shortcut is excluded where the user is now. Asked on the main queue.
    public var isExcluded: ((String) -> Bool)?
    /// Called for every bound gesture that fires (used by `--debug` and the menu).
    public var onGesture: ((Trigger) -> Void)?
    public var onActionError: ((Trigger, Error) -> Void)?
    /// Called on the main queue when a 3+ finger swipe came close but didn't fire.
    public var onNearMiss: ((NearMiss) -> Void)?

    /// `heldModifiers` reads the keyboard modifiers held right now; tests replace it.
    /// `buttonPressed` reports the physical button; nil leaves tap gestures out.
    public init(
        config: Config,
        heldModifiers: @escaping () -> CGEventFlags = { CGEventSource.flagsState(.combinedSessionState) },
        buttonPressed: (() -> Bool)? = nil
    ) throws {
        (actions, boundGestures, makeRecognizers) = try Self.build(config: config, heldModifiers: heldModifiers, buttonPressed: buttonPressed)
        self.heldModifiers = heldModifiers
        self.buttonPressed = buttonPressed
        self.zoneSizes = config.zoneSizes
    }

    /// Applies new bindings and thresholds right away, without restarting (thread-safe).
    /// Throws, and keeps the current ones, when the config is invalid.
    public func reload(_ config: Config) throws {
        let (actions, boundGestures, makeRecognizers) = try Self.build(config: config, heldModifiers: heldModifiers, buttonPressed: buttonPressed)
        lock.lock(); defer { lock.unlock() }
        self.actions = actions
        self.boundGestures = boundGestures
        self.makeRecognizers = makeRecognizers
        self.zoneSizes = config.zoneSizes
        recognizersByDevice = [:]
    }

    private static func build(
        config: Config, heldModifiers: @escaping () -> CGEventFlags, buttonPressed: (() -> Bool)?
    ) throws -> ([Trigger: [Action]], Set<Trigger>, () -> [GestureRecognizer]) {
        var actions: [Trigger: [Action]] = [:]
        var boundGestures: Set<Trigger> = []
        for binding in config.bindings {
            if try KeyCodes.flags(for: binding.holding).contains(.maskSecondaryFn) {
                throw ConfigError("\"fn\" can't be used in \"holding\": use cmd, shift, option or control.")
            }
            if binding.zone != nil, case .pinch = binding.gesture {
                throw ConfigError("A pinch can't have a \"zone\": zones apply to taps and swipes.")
            }
            let trigger = try binding.trigger()
            actions[trigger, default: []].append(try binding.action.makeAction())
            boundGestures.insert(Trigger(gesture: trigger.gesture, held: trigger.held))
        }
        let swipeThreshold = config.swipeThreshold, pinchThreshold = config.pinchThreshold
        // Taught distances, per binding (gesture plus held modifiers).
        var taughtValues: [Trigger: Double] = [:]
        for binding in config.bindings {
            guard let threshold = binding.threshold else { continue }
            guard threshold > 0, threshold < 1 else {
                throw ConfigError("\(binding.gesture): \"threshold\" must be between 0 and 1, not \(threshold).")
            }
            taughtValues[try binding.trigger()] = threshold
        }
        // Bound in any zone with the modifiers held when the gesture would fire: a binding
        // that needs ⌘ doesn't count, and doesn't lock the session, while ⌘ is up.
        let bound = boundGestures
        let isBound: IsBound = { bound.contains(Trigger(gesture: $0, held: heldModifiers())) }
        // Kept within the global value's bounds whenever it moves (see `Teach.effective`).
        let taught: (Gesture) -> Double? = { gesture in
            guard let value = taughtValues[Trigger(gesture: gesture, held: heldModifiers())] else { return nil }
            if case .pinch = gesture { return Teach.effective(value, for: gesture, global: pinchThreshold) }
            return Teach.effective(value, for: gesture, global: swipeThreshold)
        }
        let zoneSizes = config.zoneSizes
        // New gesture types plug in here.
        return (actions, boundGestures, {
            let swipe = SwipeRecognizer(threshold: swipeThreshold, isBound: isBound, zoneSizes: zoneSizes)
            let pinch = PinchRecognizer(threshold: pinchThreshold, isBound: isBound)
            swipe.taught = taught
            pinch.taught = taught
            var recognizers: [GestureRecognizer] = [swipe, pinch]
            if let buttonPressed {
                recognizers.append(TapRecognizer(isBound: isBound, isPressed: buttonPressed, zoneSizes: zoneSizes))
            }
            return recognizers
        })
    }

    /// Thread-safe: MultitouchSupport delivers each device's frames on its own thread.
    public func handle(_ frame: TouchFrame, device: UInt) {
        lock.lock()
        if let captureHandler {
            // Still counted, so a test swipe doesn't scroll the window underneath.
            fingersByDevice[device] = frame.touches.filter(\.isTouching).count
            lock.unlock()
            captureHandler(frame)
            return
        }
        guard enabled else {
            lock.unlock()
            return
        }
        let recognizers = recognizersByDevice[device] ?? makeRecognizers()
        recognizersByDevice[device] = recognizers
        fingersByDevice[device] = frame.touches.filter(\.isTouching).count
        let fired = recognizers.flatMap { r in r.process(frame).map { ($0, r.zone(for: $0)) } }
        let misses = recognizers.compactMap { $0.takeNearMiss() }
        lock.unlock()

        for miss in misses {
            DispatchQueue.main.async { self.onNearMiss?(miss) }
        }

        for (gesture, zone) in fired {
            // Read modifiers when the gesture fires, not when the action runs on the main queue.
            let trigger = Trigger(gesture: gesture, held: heldModifiers(), zone: zone)
            DispatchQueue.main.async { self.fire(trigger) }
        }
    }

    /// The actions bound to exactly this gesture, these held modifiers and this zone — plus
    /// the ones bound without a zone, which answer everywhere.
    public func actions(for trigger: Trigger) -> [Action] {
        lock.lock(); defer { lock.unlock() }
        let exact = actions[trigger] ?? []
        guard trigger.zone != .anywhere else { return exact }
        return exact + (actions[Trigger(gesture: trigger.gesture, held: trigger.held)] ?? [])
    }

    /// Whether anything answers to this gesture with these modifiers, in any zone.
    public func hasActions(gesture: Gesture, held: CGEventFlags) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return boundGestures.contains(Trigger(gesture: gesture, held: held))
    }

    func fire(_ trigger: Trigger) {
        // A zoned gesture answers to its plain name too, so excluding "1-finger tap"
        // still quiets one in a corner.
        if isExcluded?(trigger.description) == true { return }
        if trigger.zone != .anywhere,
           isExcluded?(Trigger(gesture: trigger.gesture, held: trigger.held).description) == true { return }
        onGesture?(trigger)
        for action in actions(for: trigger) {
            do { try action.perform() } catch { onActionError?(trigger, error) }
        }
    }
}
