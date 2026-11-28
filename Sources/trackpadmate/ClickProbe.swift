import CoreGraphics
import Foundation
import TrackpadMateCore

/// `trackpadmate --probe-clicks`: prints each touch session with whether the button was down
/// during it (PRESS) or not (TAP), to prove tap-vs-press fusion works before building on it.
/// Runs no engine and changes nothing. Ctrl-C to stop.
enum ClickProbe {
    /// Arrival-time window (0.1 s) forgiving the skew between the touch and click streams.
    static let grace = 0.1

    private struct Session {
        var startArrival: TimeInterval
        var maxFingers = 0
        var starts: [Int: (x: Double, y: Double)] = [:]
        var maxMove = 0.0
    }

    static func run() -> Never {
        let monitor = ClickMonitor()
        guard monitor.start() else {
            fail("could not install the click monitor (Accessibility permission?)")
        }
        monitor.onEvent = { type, button, pressed in
            print("button \(typeName(type)) #\(button) \(pressed ? "down" : "up")")
        }
        let lock = NSLock()
        nonisolated(unsafe) var sessions: [UInt: Session] = [:]
        guard let devices = MultitouchSource.start({ frame, device in
            let arrival = ClickMonitor.now()
            let touching = frame.touches.filter(\.isTouching)
            lock.lock()
            defer { lock.unlock() }
            guard !touching.isEmpty else {
                guard let session = sessions.removeValue(forKey: device) else { return }
                let pressed = monitor.downDuring(session.startArrival, arrival, grace: grace)
                print(String(
                    format: "session: %d finger(s), %.3fs, move %.4f -> %@",
                    session.maxFingers, arrival - session.startArrival, session.maxMove, pressed ? "PRESS" : "TAP"
                ))
                return
            }
            var session = sessions[device] ?? Session(startArrival: arrival)
            session.maxFingers = max(session.maxFingers, touching.count)
            for touch in touching {
                let start = session.starts[touch.identifier] ?? (touch.x, touch.y)
                session.starts[touch.identifier] = start
                session.maxMove = max(session.maxMove, hypot(touch.x - start.x, touch.y - start.y))
            }
            sessions[device] = session
        }), devices > 0 else {
            fail("no multitouch device found")
        }
        print("Probe running on \(devices) device(s). Tap and press with 1, 2, 3 fingers; Ctrl-C to stop.")
        print("Tap-to-click must be off and Look up must not be a 3-finger tap, or light taps click too.")
        RunLoop.main.run()
        fatalError("unreachable")
    }

    private static func typeName(_ type: CGEventType) -> String {
        switch type {
        case .leftMouseDown, .leftMouseUp: return "left"
        case .rightMouseDown, .rightMouseUp: return "right"
        default: return "other"
        }
    }
}
