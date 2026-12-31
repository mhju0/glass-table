// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import CoreText
import Foundation
import GlassTableDrills
import XCTest

/// The owner's bilingual rule (`DESIGN.md`): at the default text size on a 375 pt iPhone,
/// a text wraps to the same number of lines in Korean and in English, so switching the
/// language does not move the page. Measured with the app's own font, at the size and
/// width the screen gives the text.
struct LineParity {
    enum Face: String, CaseIterable {
        case regular = "Pretendard-Regular", semibold = "Pretendard-SemiBold", bold = "Pretendard-Bold"
    }

    /// Where a screen draws a text.
    struct Slot {
        let name: String, face: Face, size: CGFloat, width: CGFloat
        /// The part of a wider phone's extra width that the text gets.
        var growth: CGFloat = 1
        /// A 375 pt screen without its edges, and the text of a card on it.
        static let page: CGFloat = 375 - 2 * 18, card = page - 2 * 16
        /// The same two on a sheet.
        static let sheet: CGFloat = 375 - 2 * 20, sheetCard = sheet - 2 * 16
    }

    struct Block { let id: String, slot: Slot, ko: String, en: String }

    private(set) var blocks: [Block] = []
    private let fonts: [Face: CTFontDescriptor]

    init() throws {
        let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("../../../GlassTable/Resources").standardized
        var fonts: [Face: CTFontDescriptor] = [:]
        for face in Face.allCases {
            let file = folder.appendingPathComponent("\(face.rawValue).otf")
            let found = CTFontManagerCreateFontDescriptorsFromURL(file as CFURL) as? [CTFontDescriptor]
            fonts[face] = try XCTUnwrap(found?.first, file.path)
        }
        self.fonts = fonts
    }

    /// A text that neither language has is skipped; one that a single language has is a difference.
    mutating func add(_ id: String, _ slot: Slot, _ text: (LearningLanguage) -> String?) {
        let ko = text(.korean) ?? "", en = text(.english) ?? ""
        if !(ko.isEmpty && en.isEmpty) { blocks.append(Block(id: id, slot: slot, ko: ko, en: en)) }
    }

    /// Fails with every text whose line count depends on the language. Not every text has a
    /// wording that also matches on a 402 pt iPhone 17, so `wide` is how many may differ there.
    /// `GT_PARITY_OUT=<folder>` also writes the measurements there, as `<name>.json`.
    func check(_ name: String, wide limit: Int? = nil, file: StaticString = #filePath, line: UInt = #line) throws {
        var records: [[String: Any]] = [], broken: [String] = [], wide: [String] = [], seen: Set<String> = []
        for block in blocks where seen.insert("\(block.slot.name)\n\(block.ko)\n\(block.en)").inserted {
            let ko = lines(block.ko, block.slot), en = lines(block.en, block.slot)
            if ko.count != en.count || block.ko.isEmpty != block.en.isEmpty {
                broken.append("\(block.id) \(block.slot.name): \(ko.count) and \(en.count) lines\n  \(block.ko)\n  \(block.en)")
            }
            let room = Slot(name: "", face: block.slot.face, size: block.slot.size,
                            width: block.slot.width + (402 - 375) * block.slot.growth)
            if limit != nil, lines(block.ko, room).count != lines(block.en, room).count {
                wide.append("\(block.id) \(block.slot.name)\n  \(block.ko)\n  \(block.en)")
            }
            records.append(["id": block.id, "slot": block.slot.name, "ko": block.ko, "en": block.en,
                            "koLines": ko.count, "enLines": en.count, "koLast": ko.fill, "enLast": en.fill])
        }
        if let folder = ProcessInfo.processInfo.environment["GT_PARITY_OUT"] {
            try JSONSerialization.data(withJSONObject: records, options: [.prettyPrinted, .sortedKeys])
                .write(to: URL(fileURLWithPath: folder).appendingPathComponent("\(name).json"))
        }
        XCTAssertTrue(broken.isEmpty, "\(broken.count) of \(records.count) texts differ:\n" + broken.joined(separator: "\n"),
                      file: file, line: line)
        XCTAssertLessThanOrEqual(wide.count, limit ?? 0, "On a 402 pt phone these differ:\n" + wide.joined(separator: "\n"),
                                 file: file, line: line)
    }

    /// Pretendard has no ♦, ♣ or ♠, and the font a Mac takes them from depends on its version.
    /// They count with the width an iPhone draws, 0.865 of the text size. An iPhone draws a
    /// half size, such as 12.5, at the next whole one.
    func width(_ text: some StringProtocol, _ face: Face, _ written: CGFloat) -> CGFloat {
        let size = written.rounded(.up)
        let own = text.filter { !"♦♣♠".contains($0) }
        let font = CTFontCreateWithFontDescriptor(fonts[face]!, size, nil)
        let line = CTLineCreateWithAttributedString(NSAttributedString(
            string: String(own), attributes: [kCTFontAttributeName as NSAttributedString.Key: font]))
        return CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil)) + CGFloat(text.count - own.count) * 0.865 * size
    }

    /// Words stay whole in both languages (`KO.wordJoined`), so a greedy fill gives the line
    /// count. `fill` is the last line's share of the widest, in percent.
    private func lines(_ text: String, _ slot: Slot) -> (count: Int, fill: Int) {
        let space = width(" ", slot.face, slot.size)
        // The joined text also keeps a lone "%" with the word before it. Its other marks have no
        // width and are left out of the measurement.
        let joined = String(String.UnicodeScalarView(KO.wordJoined(text).unicodeScalars
            .filter { $0 != "\u{2060}" && $0 != "\u{FE0E}" }))
        var count = 0, last: CGFloat = 0, widest: CGFloat = 1
        for paragraph in joined.split(separator: "\n", omittingEmptySubsequences: false) {
            count += 1; last = 0
            for word in paragraph.split(separator: " ") {
                let next = width(word, slot.face, slot.size)
                if last > 0, last + space + next > slot.width { count += 1; widest = max(widest, last); last = next }
                else { last += (last > 0 ? space : 0) + next }
            }
            widest = max(widest, last)
        }
        return (count, Int(100 * last / widest))
    }
}
