import CoreGraphics
import XCTest
@testable import TrackpadMateCore

/// Light taps (no button) and presses (button down): short, still, landing together.
final class TapRecognizerTests: XCTestCase {
    private let tap2 = Gesture.tap(fingers: 2, taps: 1, pressure: .light)
    private let tap3 = Gesture.tap(fingers: 3, taps: 1, pressure: .light)
    private let press3 = Gesture.tap(fingers: 3, taps: 1, pressure: .firm)
    private let double1 = Gesture.tap(fingers: 1, taps: 2, pressure: .light)

    /// N fingers down together, held still for `hold` seconds, then lifted.
    /// With `lag`, the first finger lands alone at t=0 and the rest join `lag` later.
    private func tap(_ fingers: Int, hold: Double = 0.08, lag: Double = 0, start: Double = 0) -> [TouchFrame] {
        var hand = Hand()
        var frames: [TouchFrame] = []
        let join = start + lag
        if lag > 0 { frames.append(hand.frame([Hand.fingers(fingers)[0]], at: start)) }
        for i in 0...2 {
            frames.append(hand.frame(Hand.fingers(fingers), at: join + hold * Double(i) / 3))
        }
        frames.append(hand.frame([], at: join + hold + 0.05))
        return frames
    }

    func testTwoFingerLightTapFiresAtLift() {
        let r = TapRecognizer(isBound: only(tap2), isPressed: { false })
        let frames = tap(2)
        XCTAssertEqual(feed(r, Array(frames.dropLast())), [], "nothing before the lift")
        XCTAssertEqual(r.process(frames.last!), [tap2])
    }

    func testThreeFingerLightTapFires() {
        let r = TapRecognizer(isBound: only(tap3), isPressed: { false })
        XCTAssertEqual(feed(r, tap(3)), [tap3])
    }

    func testOneFingerTapFiresOnlyWhenBound() {
        let one = Gesture.tap(fingers: 1, taps: 1, pressure: .light)
        XCTAssertEqual(feed(TapRecognizer(isBound: only(tap2), isPressed: { false }), tap(1)), [])
        XCTAssertEqual(feed(TapRecognizer(isBound: only(one), isPressed: { false }), tap(1)), [one])
    }

    func testPressFiresFirm() {
        XCTAssertEqual(
            feed(TapRecognizer(isBound: only(tap2), isPressed: { true }), tap(2)), [],
            "a press is not a light tap"
        )
        let firm2 = Gesture.tap(fingers: 2, taps: 1, pressure: .firm)
        XCTAssertEqual(feed(TapRecognizer(isBound: only(firm2), isPressed: { true }), tap(2)), [firm2])
    }

    func testButtonDownMidSessionStillMeansPress() {
        var calls = 0
        let r = TapRecognizer(isBound: only(tap2, .tap(fingers: 2, taps: 1, pressure: .firm)), isPressed: {
            calls += 1
            return calls > 1
        })
        XCTAssertEqual(feed(r, tap(2)), [.tap(fingers: 2, taps: 1, pressure: .firm)])
    }

    func testButtonDownAtLiftStillMeansPress() {
        var lifting = false
        let firm2 = Gesture.tap(fingers: 2, taps: 1, pressure: .firm)
        let r = TapRecognizer(isBound: only(tap2, firm2), isPressed: { lifting })
        let frames = tap(2)
        XCTAssertEqual(feed(r, Array(frames.dropLast())), [])
        lifting = true // the release lands after the fingers left, as the probe saw
        XCTAssertEqual(r.process(frames.last!), [firm2])
    }

    func testMovingTouchIsNotATap() {
        var hand = Hand()
        let r = TapRecognizer(isBound: only(tap2), isPressed: { false })
        let frames = [
            hand.frame(Hand.fingers(2), at: 0),
            hand.frame(Hand.fingers(2, dx: 0.05), at: 0.1),
            hand.frame(Hand.fingers(2, dx: 0.1), at: 0.2),
            hand.frame([], at: 0.25),
        ]
        XCTAssertEqual(feed(r, frames), [])
    }

    func testLongTouchIsNotATap() {
        let r = TapRecognizer(isBound: only(tap2), isPressed: { false })
        XCTAssertEqual(feed(r, tap(2, hold: 0.5)), [])
    }

    func testStaggeredLandingIsNotATap() {
        let r = TapRecognizer(isBound: only(tap2), isPressed: { false })
        XCTAssertEqual(feed(r, tap(2, lag: 0.3)), [])
    }

    func testUnboundTapFiresNothing() {
        XCTAssertEqual(feed(TapRecognizer(isBound: { _ in false }, isPressed: { false }), tap(3)), [])
    }

    func testTwoTapsInARowFireTwice() {
        // Same identifiers reused, as MultitouchSupport reuses its slots.
        let r = TapRecognizer(isBound: only(tap2), isPressed: { false })
        XCTAssertEqual(feed(r, tap(2) + tap(2)), [tap2, tap2])
    }

    func testSingleFingerDoubleTapFiresWhenBound() {
        let one = Gesture.tap(fingers: 1, taps: 1, pressure: .light)
        let r = TapRecognizer(isBound: only(one, double1), isPressed: { false })
        XCTAssertEqual(feed(r, tap(1) + tap(1, start: 0.15)), [one, one, double1])
    }

    func testDoubleTapFiresWithoutSingleTapBound() {
        let r = TapRecognizer(isBound: only(double1), isPressed: { false })
        XCTAssertEqual(feed(r, tap(1) + tap(1, start: 0.15)), [double1])
    }

    func testTapsTooFarApartDoNotAssemble() {
        let r = TapRecognizer(isBound: only(double1), isPressed: { false })
        XCTAssertEqual(feed(r, tap(1) + tap(1, start: 0.3)), [])
    }

    func testDoubleTapNeedsSamePressure() {
        var pressing = false
        let r = TapRecognizer(isBound: only(double1), isPressed: { pressing })
        XCTAssertEqual(feed(r, tap(1)), [])
        pressing = true // the second tap presses the button: light + firm is no double tap
        XCTAssertEqual(feed(r, tap(1, start: 0.15)), [])
    }

    func testTwoFingerTapsDoNotAssemble() {
        let double2 = Gesture.tap(fingers: 2, taps: 2, pressure: .light)
        let r = TapRecognizer(isBound: only(tap2, double2), isPressed: { false })
        XCTAssertEqual(feed(r, tap(2) + tap(2, start: 0.15)), [tap2, tap2])
    }

    func testTapFiresNoSwipeOrPinch() {
        XCTAssertEqual(feed(SwipeRecognizer(threshold: 0.05), tap(2)), [])
        XCTAssertEqual(feed(PinchRecognizer(threshold: 0.03), tap(2)), [])
    }

    func testEngineFiresTapBinding() throws {
        let engine = try Engine(
            config: Config(bindings: [Binding(gesture: tap2, action: harmless)]),
            heldModifiers: { [] }, buttonPressed: { false }
        )
        let fired = expectation(description: "tap fires")
        engine.onGesture = { trigger in
            XCTAssertEqual(trigger.gesture, self.tap2)
            fired.fulfill()
        }
        var hand = Hand()
        for frame in tap(2) { engine.handle(frame, device: 1) }
        _ = hand
        wait(for: [fired], timeout: 1)
    }

    func testEngineFiresDoubleTapBinding() throws {
        let engine = try Engine(
            config: Config(bindings: [Binding(gesture: double1, action: harmless)]),
            heldModifiers: { [] }, buttonPressed: { false }
        )
        let fired = expectation(description: "double tap fires")
        engine.onGesture = { trigger in
            XCTAssertEqual(trigger.gesture, self.double1)
            fired.fulfill()
        }
        for frame in tap(1) + tap(1, start: 0.15) { engine.handle(frame, device: 1) }
        wait(for: [fired], timeout: 1)
    }

    func testEngineWithoutMonitorNeverFiresTap() throws {
        let engine = try Engine(
            config: Config(bindings: [Binding(gesture: tap2, action: harmless)]),
            heldModifiers: { [] }, buttonPressed: nil
        )
        let fired = expectation(description: "nothing fires")
        fired.isInverted = true
        engine.onGesture = { _ in fired.fulfill() }
        for frame in tap(2) { engine.handle(frame, device: 1) }
        wait(for: [fired], timeout: 0.2)
    }

    func testTapCodableRoundTrip() throws {
        let json = #"{"type":"tap","fingers":2,"taps":1,"pressure":"light"}"#
        let gesture = try JSONDecoder().decode(Gesture.self, from: Data(json.utf8))
        XCTAssertEqual(gesture, tap2)
        let written = String(decoding: try JSONEncoder().encode(press3), as: UTF8.self)
        XCTAssertTrue(written.contains(#""type":"tap""#), written)
        XCTAssertTrue(written.contains(#""pressure":"firm""#), written)
        XCTAssertEqual(tap2.description, "2-finger tap")
        XCTAssertEqual(press3.description, "3-finger press")
        XCTAssertEqual(tap2.fingers, 2)
    }

    func testDraftRoundTripsTap() throws {
        let binding = Binding(gesture: tap3, holding: ["cmd"], action: .key("v", modifiers: ["cmd"]))
        XCTAssertEqual(BindingDraft(binding).binding, binding)
        var draft = BindingDraft()
        draft.record(tap2)
        XCTAssertEqual(draft.kind, .tap)
        XCTAssertEqual(draft.gesture, tap2)
    }

    func testDraftKeepsDoubleTap() {
        var draft = BindingDraft()
        draft.record(double1)
        XCTAssertEqual(draft.kind, .tap)
        XCTAssertEqual(draft.gesture, double1, "recording a double tap must not narrow it to a single tap")
        let binding = Binding(gesture: double1, action: .key("v", modifiers: ["cmd"]))
        XCTAssertEqual(BindingDraft(binding).binding, binding, "editing a double-tap binding must keep its taps")
    }

    func testIsMultiTap() {
        XCTAssertTrue(Gesture.tap(fingers: 1, taps: 2, pressure: .light).isMultiTap)
        XCTAssertFalse(Gesture.tap(fingers: 1, taps: 1, pressure: .light).isMultiTap)
        XCTAssertFalse(Gesture.swipe(fingers: 3, direction: .up).isMultiTap)
    }
}
