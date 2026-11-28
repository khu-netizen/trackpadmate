import XCTest
@testable import TrackpadMateCore

/// Small corners, thin edge strips, large center.
final class TrackpadZoneTests: XCTestCase {
    private let sizes = TrackpadZoneSizes()

    func testCorners() {
        XCTAssertEqual(sizes.zone(at: (0.05, 0.95)), .topLeft)
        XCTAssertEqual(sizes.zone(at: (0.95, 0.95)), .topRight)
        XCTAssertEqual(sizes.zone(at: (0.05, 0.05)), .bottomLeft)
        XCTAssertEqual(sizes.zone(at: (0.95, 0.05)), .bottomRight)
    }

    func testEdgesExcludeCorners() {
        XCTAssertEqual(sizes.zone(at: (0.5, 0.95)), .top)
        XCTAssertEqual(sizes.zone(at: (0.5, 0.05)), .bottom)
        XCTAssertEqual(sizes.zone(at: (0.05, 0.5)), .left)
        XCTAssertEqual(sizes.zone(at: (0.95, 0.5)), .right)
    }

    func testCenterIsLarge() {
        XCTAssertEqual(sizes.zone(at: (0.5, 0.5)), .center)
        XCTAssertEqual(sizes.zone(at: (0.15, 0.5)), .center)
        XCTAssertEqual(sizes.zone(at: (0.5, 0.8)), .center)
    }

    func testStripsEndAtCorners() {
        // Beside the corner square but inside the top band's depth: left, not top.
        XCTAssertEqual(sizes.zone(at: (0.05, 0.85)), .left)
        // Inside the top band and past the corner column: top.
        XCTAssertEqual(sizes.zone(at: (0.15, 0.95)), .top)
    }

    func testAspectKeepsCornersSquare() {
        // Same normalized spot: a corner on a square pad, the top strip on a wide one.
        XCTAssertEqual(sizes.zone(at: (0.1, 0.95), aspect: 1), .topLeft)
        XCTAssertEqual(sizes.zone(at: (0.1, 0.95), aspect: 1.6), .top)
    }

    func testCustomSizes() {
        let big = TrackpadZoneSizes(corner: 0.2, topBottom: 0.2, sides: 0.2)
        XCTAssertEqual(big.zone(at: (0.15, 0.85)), .topLeft)
        XCTAssertEqual(big.zone(at: (0.5, 0.85)), .top)
        XCTAssertEqual(big.zone(at: (0.15, 0.5)), .left)
        XCTAssertEqual(big.zone(at: (0.5, 0.5)), .center)
    }

    func testCoveringUsesCentroid() {
        XCTAssertEqual(sizes.zone(covering: [(0.04, 0.94), (0.06, 0.96)]), .topLeft)
        XCTAssertEqual(sizes.zone(covering: []), .anywhere)
    }

    func testZoneDescriptions() {
        XCTAssertEqual(TrackpadZone.topLeft.description, "top left")
        XCTAssertEqual(TrackpadZone.bottomRight.description, "bottom right")
        XCTAssertEqual(TrackpadZone.center.description, "center")
    }

    /// Fingers down at (x, y), held still, then lifted.
    private func tap(at x: Double, y: Double, fingers: Int = 1, start: Double = 0) -> [TouchFrame] {
        var hand = Hand()
        let touches = (0..<fingers).map { Touch(x: x + Double($0) * 0.1, y: y, identifier: $0) }
        return [
            hand.frame(touches, at: start),
            hand.frame(touches, at: start + 0.05),
            hand.frame([], at: start + 0.13),
        ]
    }

    /// Two fingers landing at the left edge, swiping right, lifting: quick and short,
    /// as a 2-finger swipe must be.
    private func swipeRightFromLeftEdge() -> [TouchFrame] {
        var hand = Hand()
        func at(_ dx: Double, _ t: Double) -> TouchFrame {
            hand.frame([Touch(x: dx, y: 0.5, identifier: 0), Touch(x: 0.1 + dx, y: 0.5, identifier: 1)], at: t)
        }
        return [at(0, 0), at(0.05, 0.05), at(0.1, 0.1), at(0.15, 0.15), hand.frame([], at: 0.2)]
    }

    func testTapReportsCornerZone() {
        let one = Gesture.tap(fingers: 1, taps: 1, pressure: .light)
        let r = TapRecognizer(isBound: only(one), isPressed: { false })
        XCTAssertEqual(feed(r, tap(at: 0.05, y: 0.95)), [one])
        XCTAssertEqual(r.zone(for: one), .topLeft)
    }

    func testTapReportsEdgeZone() {
        let one = Gesture.tap(fingers: 1, taps: 1, pressure: .light)
        let r = TapRecognizer(isBound: only(one), isPressed: { false })
        XCTAssertEqual(feed(r, tap(at: 0.5, y: 0.95)), [one])
        XCTAssertEqual(r.zone(for: one), .top)
    }

    func testTapReportsCenterZone() {
        let one = Gesture.tap(fingers: 1, taps: 1, pressure: .light)
        let r = TapRecognizer(isBound: only(one), isPressed: { false })
        XCTAssertEqual(feed(r, tap(at: 0.5, y: 0.5)), [one])
        XCTAssertEqual(r.zone(for: one), .center)
    }

    func testSwipeReportsStartZone() {
        let right = Gesture.swipe(fingers: 2, direction: .right)
        let r = SwipeRecognizer(isBound: only(right))
        XCTAssertEqual(feed(r, swipeRightFromLeftEdge()), [right])
        XCTAssertEqual(r.zone(for: right), .left)
    }

    func testPinchReportsAnywhere() {
        XCTAssertEqual(PinchRecognizer().zone(for: .pinch(fingers: 2, direction: .in)), .anywhere)
    }

    func testZonedBindingAnswersOnlyItsZone() throws {
        let tap = Gesture.tap(fingers: 1, taps: 1, pressure: .light)
        let engine = try Engine(
            config: Config(bindings: [Binding(gesture: tap, action: harmless, zone: .topLeft)]),
            heldModifiers: { [] }, buttonPressed: { false }
        )
        XCTAssertFalse(engine.actions(for: Trigger(gesture: tap, held: [], zone: .topLeft)).isEmpty)
        XCTAssertTrue(engine.actions(for: Trigger(gesture: tap, held: [], zone: .center)).isEmpty)
        XCTAssertTrue(engine.actions(for: Trigger(gesture: tap, held: [])).isEmpty)
    }

    func testUnzonedBindingAnswersEverywhere() throws {
        let tap = Gesture.tap(fingers: 1, taps: 1, pressure: .light)
        let engine = try Engine(
            config: Config(bindings: [Binding(gesture: tap, action: harmless)]),
            heldModifiers: { [] }, buttonPressed: { false }
        )
        XCTAssertFalse(engine.actions(for: Trigger(gesture: tap, held: [], zone: .topLeft)).isEmpty)
        XCTAssertFalse(engine.actions(for: Trigger(gesture: tap, held: [], zone: .center)).isEmpty)
    }

    func testEngineFiresZonedTap() throws {
        let one = Gesture.tap(fingers: 1, taps: 1, pressure: .light)
        let engine = try Engine(
            config: Config(bindings: [Binding(gesture: one, action: harmless, zone: .topLeft)]),
            heldModifiers: { [] }, buttonPressed: { false }
        )
        let fired = expectation(description: "zoned tap fires")
        engine.onGesture = { trigger in
            XCTAssertEqual(trigger.zone, .topLeft)
            XCTAssertFalse(engine.actions(for: trigger).isEmpty)
            fired.fulfill()
        }
        for frame in tap(at: 0.05, y: 0.95) { engine.handle(frame, device: 1) }
        wait(for: [fired], timeout: 1)
    }

    func testEngineZonesLeftRightCenterTaps() throws {
        let one = Gesture.tap(fingers: 1, taps: 1, pressure: .light)
        let engine = try Engine(
            config: Config(bindings: [Binding(gesture: one, action: harmless)]),
            heldModifiers: { [] }, buttonPressed: { false }
        )
        var zones: [TrackpadZone] = []
        let done = expectation(description: "three taps fire")
        done.expectedFulfillmentCount = 3
        engine.onGesture = { trigger in
            zones.append(trigger.zone)
            XCTAssertFalse(engine.actions(for: trigger).isEmpty)
            done.fulfill()
        }
        for frame in tap(at: 0.05, y: 0.5, start: 0) { engine.handle(frame, device: 1) }
        for frame in tap(at: 0.95, y: 0.5, start: 1) { engine.handle(frame, device: 1) }
        for frame in tap(at: 0.5, y: 0.5, start: 2) { engine.handle(frame, device: 1) }
        wait(for: [done], timeout: 1)
        XCTAssertEqual(zones, [.left, .right, .center])
    }

    func testPinchZoneIsRefused() {
        XCTAssertThrowsError(try Engine(config: Config(bindings: [
            Binding(gesture: .pinch(fingers: 2, direction: .in), action: harmless, zone: .top),
        ]), heldModifiers: { [] }))
    }

    func testExclusionPlainNameQuietsZoned() throws {
        let tap = Gesture.tap(fingers: 1, taps: 1, pressure: .light)
        let engine = try Engine(
            config: Config(bindings: [Binding(gesture: tap, action: harmless, zone: .topLeft)]),
            heldModifiers: { [] }, buttonPressed: { false }
        )
        engine.isExcluded = { $0 == "1-finger tap" }
        var fired = false
        engine.onGesture = { _ in fired = true }
        engine.fire(Trigger(gesture: tap, held: [], zone: .topLeft))
        XCTAssertFalse(fired)
    }

    func testTriggerDescriptionWithZone() {
        XCTAssertEqual(
            Trigger(gesture: .tap(fingers: 1, taps: 1, pressure: .light), held: [], zone: .topLeft).description,
            "1-finger tap in top left"
        )
        XCTAssertEqual(
            Trigger(gesture: .swipe(fingers: 3, direction: .up), held: [], zone: .left).description,
            "3-finger swipe up in left"
        )
    }

    func testDraftPreservesZone() {
        let zoned = Binding(gesture: .tap(fingers: 1, taps: 2, pressure: .light), action: .key("left", modifiers: []), zone: .left)
        XCTAssertEqual(BindingDraft(zoned).binding?.zone, .left)
    }

    func testRecordKeepsEdgeZone() {
        var draft = BindingDraft()
        draft.record(.tap(fingers: 1, taps: 2, pressure: .light), zone: .left)
        XCTAssertEqual(draft.zone, .left)
        XCTAssertEqual(draft.gesture, .tap(fingers: 1, taps: 2, pressure: .light))
    }

    func testRecordCenterStaysUnzoned() {
        var draft = BindingDraft()
        draft.record(.tap(fingers: 1, taps: 1, pressure: .light), zone: .center)
        XCTAssertNil(draft.zone)
    }

    func testRecordPinchDropsZone() {
        var draft = BindingDraft()
        draft.record(.pinch(fingers: 2, direction: .in), zone: .topLeft)
        XCTAssertNil(draft.zone)
    }

    func testZonedBindingsCoexistByZone() {
        let double = Gesture.tap(fingers: 1, taps: 2, pressure: .light)
        let left = Binding(gesture: double, action: .key("left", modifiers: []), zone: .left)
        let right = Binding(gesture: double, action: .key("right", modifiers: []), zone: .right)
        XCTAssertNil(BindingEdits.clash(with: right, editing: nil, in: [left]))
        XCTAssertEqual(BindingEdits.save(right, editing: nil, in: [left]), [left, right])
        let leftAgain = Binding(gesture: double, action: .key("tab", modifiers: []), zone: .left)
        XCTAssertEqual(BindingEdits.clash(with: leftAgain, editing: nil, in: [left]), 0)
    }

    func testBindingCodableWithZone() throws {
        let binding = Binding(gesture: .tap(fingers: 1, taps: 1, pressure: .light), action: .key("v", modifiers: ["cmd"]), zone: .topLeft)
        XCTAssertEqual(try JSONDecoder().decode(Binding.self, from: JSONEncoder().encode(binding)), binding)
        let config = try JSONDecoder().decode(Config.self, from: Data(#"{"bindings":[]}"#.utf8))
        XCTAssertEqual(config.cornerSize, 0.125)
        XCTAssertEqual(config.edgeDepthTopBottom, 0.1)
        XCTAssertEqual(config.edgeDepthSides, 0.1)
    }
}
