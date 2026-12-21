import AppKit
import XCTest
@testable import VoiceCore

@MainActor
final class PasteboardSnapshotTests: XCTestCase {
    func testSnapshotRestoresMultiplePasteboardTypesLosslessly() {
        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.releaseGlobally() }

        let customType = NSPasteboard.PasteboardType("studio.butea.test.binary")
        let binaryPayload = Data([0xDE, 0xAD, 0xBE, 0xEF, 0x01, 0x02])

        let originalItem = NSPasteboardItem()
        originalItem.setString("original clipboard text", forType: .string)
        originalItem.setData(binaryPayload, forType: customType)
        pasteboard.clearContents()
        pasteboard.writeObjects([originalItem])

        let snapshot = PasteboardSnapshot.capture(from: pasteboard)

        ClipboardOnlyInjector.writePlainText("temporary transcript", to: pasteboard, markTransient: true)
        XCTAssertEqual(pasteboard.string(forType: .string), "temporary transcript")
        XCTAssertNil(pasteboard.data(forType: customType))

        snapshot.restore(to: pasteboard)
        XCTAssertEqual(pasteboard.string(forType: .string), "original clipboard text")
        XCTAssertEqual(pasteboard.data(forType: customType), binaryPayload)
    }
}
