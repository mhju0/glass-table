// Copyright (c) 2026 Michael Ju (github.com/mhju0)
@testable import GlassTable
import GlassTableDrills
import XCTest

/// A failed file step is told in a system alert on the recovery screen and on a page in Settings.
final class AlertLineParityTests: XCTestCase {
    func testFileMessagesWrapAlikeInBothLanguages() throws {
        let messages: [ProgressFileFailure] = [
            .read, .export, .reset,
            .importing(ProgressCommandError.staleImport), .importing(ProgressCommandError.unsavedProgress),
            .importing(CocoaError(.fileWriteOutOfSpace)),
            .importing(StoreError.notDecodable), .importing(StoreError.unsupportedSchemaVersion(found: 99, supported: 24)),
            .importing(StoreError.invalidProgress), .importing(StoreError.fileTooLarge(maximumBytes: 64 * 1_048_576))
        ]
        var parity = try LineParity()
        for failure in messages {
            let korean = failure.message(in: .korean), english = failure.message(in: .english)
            XCTAssertEqual(alertLines(korean), alertLines(english), "\(korean)\n\(english)")
            parity.add("file message", .init(name: "Settings page", face: .regular, size: 17, width: LineParity.Slot.page)) {
                failure.message(in: $0)
            }
        }
        try parity.check("file-messages", wide: 0)
    }

    /// iOS 26 gives an alert's message 260 pt on every iPhone, in the system font at 15 pt.
    private func alertLines(_ text: String) -> Int {
        let font = UIFont.systemFont(ofSize: 15), style = NSMutableParagraphStyle()
        style.lineBreakStrategy = [.hangulWordPriority, .standard]
        let box = (text as NSString).boundingRect(
            with: CGSize(width: 260, height: CGFloat.greatestFiniteMagnitude), options: .usesLineFragmentOrigin,
            attributes: [.font: font, .paragraphStyle: style], context: nil)
        return Int((box.height / font.lineHeight).rounded())
    }
}
