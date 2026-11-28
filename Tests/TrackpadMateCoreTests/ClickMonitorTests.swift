import CoreGraphics
import XCTest
@testable import TrackpadMateCore

/// The button-state stream behind tap-vs-press: a touch with the button down is a press.
final class ClickStateTests: XCTestCase {
    func testLeftClickDownUp() {
        var s = ClickState()
        XCTAssertFalse(s.pressed)
        s.event(type: .leftMouseDown, buttonNumber: 0, at: 1.0)
        XCTAssertTrue(s.pressed)
        s.event(type: .leftMouseUp, buttonNumber: 0, at: 1.2)
        XCTAssertFalse(s.pressed)
        XCTAssertEqual(s.holds, [ClickState.Hold(down: 1.0, up: 1.2)])
    }

    func testRightClickIsAPressToo() {
        var s = ClickState()
        s.event(type: .rightMouseDown, buttonNumber: 1, at: 2.0)
        XCTAssertTrue(s.pressed)
        s.event(type: .rightMouseUp, buttonNumber: 1, at: 2.1)
        XCTAssertFalse(s.pressed)
        XCTAssertEqual(s.holds, [ClickState.Hold(down: 2.0, up: 2.1)])
    }

    func testMiddleButtonUsesItsNumber() {
        var s = ClickState()
        s.event(type: .otherMouseDown, buttonNumber: 2, at: 3.0)
        XCTAssertTrue(s.pressed)
        s.event(type: .otherMouseUp, buttonNumber: 2, at: 3.05)
        XCTAssertFalse(s.pressed)
        XCTAssertEqual(s.holds, [ClickState.Hold(down: 3.0, up: 3.05)])
    }

    func testOverlappingButtonsHoldUntilBothAreUp() {
        var s = ClickState()
        s.event(type: .leftMouseDown, buttonNumber: 0, at: 1.0)
        s.event(type: .rightMouseDown, buttonNumber: 1, at: 1.1)
        s.event(type: .leftMouseUp, buttonNumber: 0, at: 1.2)
        XCTAssertTrue(s.pressed, "right is still down")
        s.event(type: .rightMouseUp, buttonNumber: 1, at: 1.3)
        XCTAssertFalse(s.pressed)
        XCTAssertEqual(s.holds, [ClickState.Hold(down: 1.0, up: 1.3)])
    }

    func testUpWithoutDownIsIgnored() {
        var s = ClickState()
        s.event(type: .leftMouseUp, buttonNumber: 0, at: 1.0)
        XCTAssertFalse(s.pressed)
        XCTAssertEqual(s.holds, [])
    }

    func testUnrelatedTypesAreIgnored() {
        var s = ClickState()
        for type: CGEventType in [.mouseMoved, .leftMouseDragged, .keyDown, .scrollWheel, .flagsChanged] {
            s.event(type: type, buttonNumber: 0, at: 1.0)
        }
        XCTAssertFalse(s.pressed)
        XCTAssertEqual(s.holds, [])
    }

    func testDownDuringFindsOverlap() {
        var s = ClickState()
        s.event(type: .leftMouseDown, buttonNumber: 0, at: 1.0)
        s.event(type: .leftMouseUp, buttonNumber: 0, at: 1.2)
        XCTAssertFalse(s.downDuring(0.5, 0.9))
        XCTAssertFalse(s.downDuring(1.3, 2.0))
        XCTAssertTrue(s.downDuring(0.5, 1.0), "touching the down edge counts")
        XCTAssertTrue(s.downDuring(1.2, 2.0), "touching the up edge counts")
        XCTAssertTrue(s.downDuring(0.5, 2.0))
        XCTAssertTrue(s.downDuring(1.05, 1.1))
    }

    func testDownDuringSeesAnOpenHold() {
        var s = ClickState()
        s.event(type: .leftMouseDown, buttonNumber: 0, at: 1.0)
        XCTAssertFalse(s.downDuring(0.5, 0.9))
        XCTAssertTrue(s.downDuring(0.5, 1.5))
        XCTAssertTrue(s.downDuring(2.0, 3.0), "still down counts for later windows too")
    }

    func testGraceWidensBothSides() {
        var s = ClickState()
        s.event(type: .leftMouseDown, buttonNumber: 0, at: 1.0)
        s.event(type: .leftMouseUp, buttonNumber: 0, at: 1.2)
        XCTAssertTrue(s.downDuring(0.5, 0.95, grace: 0.1))
        XCTAssertTrue(s.downDuring(1.25, 2.0, grace: 0.1))
        XCTAssertFalse(s.downDuring(0.5, 0.8, grace: 0.1))
    }
}
