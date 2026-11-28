import CoreGraphics
import XCTest
@testable import TrackpadMateCore

/// Middle-click (and friends) posted where the cursor is, for bound presses.
final class MouseClickTests: XCTestCase {
    func testButtonMapping() {
        XCTAssertEqual(MouseClickAction.types(for: .left).down, .leftMouseDown)
        XCTAssertEqual(MouseClickAction.types(for: .left).up, .leftMouseUp)
        XCTAssertEqual(MouseClickAction.types(for: .middle).down, .otherMouseDown)
        XCTAssertEqual(MouseClickAction.types(for: .middle).up, .otherMouseUp)
        XCTAssertEqual(MouseClickAction.types(for: .right).down, .rightMouseDown)
        XCTAssertEqual(MouseClickAction.types(for: .right).up, .rightMouseUp)
        XCTAssertEqual(MouseClickAction.cgButton(for: .left), .left)
        XCTAssertEqual(MouseClickAction.cgButton(for: .middle), .center)
        XCTAssertEqual(MouseClickAction.cgButton(for: .right), .right)
        XCTAssertEqual(MouseClickAction.buttonNumber(for: .left), 0)
        XCTAssertEqual(MouseClickAction.buttonNumber(for: .middle), 2)
        XCTAssertEqual(MouseClickAction.buttonNumber(for: .right), 1)
    }

    func testAppKitPointConvertsToQuartz() {
        // AppKit counts up from the bottom-left, Quartz down from the top-left.
        XCTAssertEqual(MouseClickAction.quartz(CGPoint(x: 100, y: 100), mainHeight: 800), CGPoint(x: 100, y: 700))
        XCTAssertEqual(MouseClickAction.quartz(CGPoint(x: 0, y: 0), mainHeight: 900), CGPoint(x: 0, y: 900))
    }

    func testUnknownButtonRejected() {
        let json = #"{"type":"mouse","button":"hyper"}"#
        XCTAssertThrowsError(try JSONDecoder().decode(ActionSpec.self, from: Data(json.utf8)))
    }

    func testMouseSpecRoundTrip() throws {
        let json = #"{"type":"mouse","button":"middle"}"#
        XCTAssertEqual(try JSONDecoder().decode(ActionSpec.self, from: Data(json.utf8)), .mouse(.middle))
        let written = String(decoding: try JSONEncoder().encode(ActionSpec.mouse(.middle)), as: UTF8.self)
        XCTAssertTrue(written.contains(#""type":"mouse""#), written)
        XCTAssertEqual(ActionSpec.mouse(.middle).description, "Middle click")
        XCTAssertEqual(ActionSpec.mouse(.left).description, "Left click")
    }

    func testDraftRoundTripsMouse() throws {
        let binding = Binding(
            gesture: .tap(fingers: 3, taps: 1, pressure: .firm),
            action: .mouse(.middle)
        )
        XCTAssertEqual(BindingDraft(binding).binding, binding)
    }

    func testSwitchingActionKindPreservesClick() {
        var draft = BindingDraft()
        draft.actionKind = .click
        draft.clickButton = .right
        draft.actionKind = .shortcut
        draft.key = "a"
        XCTAssertEqual(draft.action, .key("a", modifiers: []))
        draft.actionKind = .click
        XCTAssertEqual(draft.action, .mouse(.right))
    }
}

/// The native click behind a bound press is swallowed; everything else passes.
final class ClickFilterTests: XCTestCase {
    func testDropsLeftClickWhenPressBound() {
        var f = ClickFilter()
        XCTAssertTrue(f.shouldDrop(type: .leftMouseDown, pressBound: true))
        XCTAssertTrue(f.shouldDrop(type: .leftMouseUp, pressBound: true))
    }

    func testPassesWhenUnbound() {
        var f = ClickFilter()
        XCTAssertFalse(f.shouldDrop(type: .leftMouseDown, pressBound: false))
        XCTAssertFalse(f.shouldDrop(type: .leftMouseUp, pressBound: false))
    }

    func testLatchDropsUpEvenIfUnboundByThen() {
        var f = ClickFilter()
        XCTAssertTrue(f.shouldDrop(type: .leftMouseDown, pressBound: true))
        XCTAssertTrue(f.shouldDrop(type: .leftMouseUp, pressBound: false), "the click's own release still drops")
        XCTAssertFalse(f.shouldDrop(type: .leftMouseDown, pressBound: false), "latch cleared")
    }

    func testDragDropsWhileLatched() {
        var f = ClickFilter()
        XCTAssertTrue(f.shouldDrop(type: .leftMouseDown, pressBound: true))
        XCTAssertTrue(f.shouldDrop(type: .leftMouseDragged, pressBound: true))
        XCTAssertTrue(f.shouldDrop(type: .leftMouseUp, pressBound: true))
    }

    func testRightAndOtherNeverDrop() {
        var f = ClickFilter()
        for type in [CGEventType.rightMouseDown, .rightMouseUp, .otherMouseDown, .otherMouseUp] {
            XCTAssertFalse(f.shouldDrop(type: type, pressBound: true))
        }
    }
}

/// One tap watches and filters: a dropped press must still read as a press.
final class ClickStreamTests: XCTestCase {
    func testDroppedPressStillReadsAsPress() {
        var s = ClickStream()
        s.filtering = true
        XCTAssertTrue(s.decide(type: .leftMouseDown, buttonNumber: 0, pressBound: true, at: 1.0))
        XCTAssertTrue(s.state.pressed, "observation runs before the drop")
        XCTAssertTrue(s.state.downDuring(0.9, 1.1))
        XCTAssertTrue(s.decide(type: .leftMouseUp, buttonNumber: 0, pressBound: true, at: 1.2))
        XCTAssertFalse(s.state.pressed)
    }

    func testWithoutFilteringNothingDrops() {
        var s = ClickStream()
        XCTAssertFalse(s.decide(type: .leftMouseDown, buttonNumber: 0, pressBound: true, at: 1.0))
        XCTAssertTrue(s.state.pressed)
    }
}
