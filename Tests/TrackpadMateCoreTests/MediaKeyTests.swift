import XCTest
@testable import TrackpadMateCore

/// Media keys post system-defined events; only the pure parts run here (never `perform`,
/// which would turn the test machine's volume up and down).
final class MediaKeyTests: XCTestCase {
    func testNxKeyCodes() {
        XCTAssertEqual(MediaKey.volumeUp.nxKeyCode, 0) // NX_KEYTYPE_SOUND_UP
        XCTAssertEqual(MediaKey.volumeDown.nxKeyCode, 1) // NX_KEYTYPE_SOUND_DOWN
        XCTAssertEqual(MediaKey.mute.nxKeyCode, 7) // NX_KEYTYPE_MUTE
    }

    func testEventDataLayout() {
        XCTAssertEqual(MediaKeyAction.data1(keyCode: 0, down: true), 0xA00)
        XCTAssertEqual(MediaKeyAction.data1(keyCode: 0, down: false), 0xB00)
        XCTAssertEqual(MediaKeyAction.data1(keyCode: 7, down: true), (7 << 16) | 0xA00)
    }

    func testPressRoundTrip() {
        for key in MediaKey.allCases {
            for down in [true, false] {
                let decoded = MediaKey.press(subtype: 8, data1: MediaKeyAction.data1(keyCode: key.nxKeyCode, down: down))
                XCTAssertEqual(decoded?.key, key)
                XCTAssertEqual(decoded?.down, down)
            }
        }
        XCTAssertNil(MediaKey.press(subtype: 7, data1: 0xA00))
        XCTAssertNil(MediaKey.press(subtype: 8, data1: MediaKeyAction.data1(keyCode: 16, down: true)))
    }

    func testMediaSpecCodable() throws {
        let spec = ActionSpec.media(.volumeUp)
        XCTAssertEqual(try JSONDecoder().decode(ActionSpec.self, from: JSONEncoder().encode(spec)), spec)
        let json = #"{"type":"media","key":"mute"}"#
        XCTAssertEqual(try JSONDecoder().decode(ActionSpec.self, from: Data(json.utf8)), .media(.mute))
        XCTAssertThrowsError(try JSONDecoder().decode(ActionSpec.self, from: Data(#"{"type":"media","key":"play"}"#.utf8)))
    }

    func testMediaDescription() throws {
        XCTAssertEqual(ActionSpec.media(.volumeUp).description, "Volume up")
        XCTAssertTrue(ActionSpec.media(.mute).keyCaps.isEmpty)
        XCTAssertTrue(try ActionSpec.media(.volumeDown).makeAction() is MediaKeyAction)
    }

    func testDraftRoundTripsMedia() {
        let binding = Binding(gesture: .tap(fingers: 1, taps: 1, pressure: .light), action: .media(.volumeDown))
        let draft = BindingDraft(binding)
        XCTAssertEqual(draft.actionKind, .media)
        XCTAssertEqual(draft.mediaKey, .volumeDown)
        XCTAssertEqual(draft.binding, binding)
    }
}
