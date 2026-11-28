import AppKit
import XCTest
@testable import TrackpadMateCore

/// The menu mark draws without crashing, at menu size, as a template.
final class MenuIconTests: XCTestCase {
    func testMenuBarIcon() {
        let image = MenuBarIcon.image()
        XCTAssertEqual(image.size, NSSize(width: 22, height: 22))
        XCTAssertTrue(image.isTemplate)
    }
}
