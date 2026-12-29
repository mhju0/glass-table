// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import CoreText
import Foundation
@testable import GlassTableDrills
import XCTest

/// The owner's bilingual rule (`DESIGN.md`): at the default text size on a 375 pt iPhone,
/// every block of lesson text wraps to the same number of lines in Korean and in English,
/// so switching the language does not move the page. Measured with the app's own font at the
/// sizes and widths of the lesson screens. `GT_PARITY_OUT=<file>` writes every block as JSON.
final class LessonLineParityTests: XCTestCase {
    private enum Face: String { case regular = "Pretendard-Regular", semibold = "Pretendard-SemiBold", bold = "Pretendard-Bold" }

    private struct Slot {
        let name: String, face: Face, size: CGFloat, width: CGFloat
        static let page: CGFloat = 375 - 2 * 18
        static let title = Slot(name: "title", face: .bold, size: 26, width: page)
        static let prose = Slot(name: "prose", face: .regular, size: 16, width: page)
        static let feedback = Slot(name: "feedback", face: .regular, size: 16, width: page - 2 * 16)
        static let choice = Slot(name: "choice", face: .bold, size: 17, width: page)
        static let halfChoice = Slot(name: "half choice", face: .bold, size: 17, width: (page - 8) / 2)
    }

    private struct Block { let id: String, slot: Slot, ko: String, en: String }

    func testLessonTextWrapsToTheSameNumberOfLinesInBothLanguages() throws {
        let blocks = Self.blocks()
        XCTAssertGreaterThan(blocks.count, 4_000)
        let fonts = try Self.fonts()
        var records: [[String: Any]] = [], broken: [String] = []
        for block in blocks {
            let font = try XCTUnwrap(fonts[block.slot.face]).sized(block.slot.size)
            let ko = Self.lines(block.ko, font: font, width: block.slot.width)
            let en = Self.lines(block.en, font: font, width: block.slot.width)
            if ko.count != en.count {
                broken.append("\(block.id) \(block.slot.name): \(ko.count) and \(en.count) lines\n  \(block.ko)\n  \(block.en)")
            }
            records.append(["id": block.id, "slot": block.slot.name, "ko": block.ko, "en": block.en,
                            "koLines": ko.count, "enLines": en.count, "koLast": ko.fill, "enLast": en.fill])
        }
        if let path = ProcessInfo.processInfo.environment["GT_PARITY_OUT"] {
            try JSONSerialization.data(withJSONObject: records, options: [.prettyPrinted, .sortedKeys])
                .write(to: URL(fileURLWithPath: path))
        }
        XCTAssertTrue(broken.isEmpty, "\(broken.count) of \(blocks.count) blocks differ:\n" + broken.joined(separator: "\n"))
    }

    /// "2을" and "13가" read wrong aloud, so each particle after a digit, a Latin letter or a %
    /// has to follow the reading of what stands before it.
    func testParticlesFollowTheReadingOfDigitsAndLetters() throws {
        let pattern = try NSRegularExpression(
            pattern: "([0-9A-Za-z%]+)(은|는|이|가|을|를|과|와|으로|로|이에요|예요)(?![가-힣])")
        var wrong: Set<String> = []
        for block in Self.blocks() {
            let text = block.ko as NSString
            for match in pattern.matches(in: block.ko, range: NSRange(location: 0, length: text.length)) {
                let word = text.substring(with: match.range(at: 1)), particle = text.substring(with: match.range(at: 2))
                let expected = switch particle {
                case "은", "는": KO.topic(word)
                case "이", "가": KO.subject(word)
                case "을", "를": KO.object(word)
                case "과", "와": KO.and(word)
                case "으로", "로": KO.instrumental(word)
                default: String(KO.copula(word).dropLast())
                }
                if expected != word + particle { wrong.insert("\(block.id): \(word)\(particle)") }
            }
        }
        XCTAssertEqual(wrong.sorted(), [])
    }

    // MARK: - What the lesson screens show

    private static func blocks() -> [Block] {
        var blocks: [Block] = []
        func add(_ id: String, _ slot: Slot, _ text: (LearningLanguage) -> String?) {
            guard let ko = text(.korean), let en = text(.english), !(ko.isEmpty && en.isEmpty) else { return }
            blocks.append(Block(id: id, slot: slot, ko: ko, en: en))
        }
        for unit in UnitALesson.allCases {
            for activity in UnitAContentV1.activities(for: unit) {
                add(activity.id, .title) { activity.title(in: $0) }
                add(activity.id, .prose) { activity.body(in: $0) }
                let two = activity.choices.count == 2
                for index in activity.choices.indices {
                    add("\(activity.id) \(index)", two ? .halfChoice : .choice) { activity.options(in: $0)[index] }
                    add("\(activity.id) \(index)", .feedback) { activity.feedback(in: $0, for: index) }
                }
            }
        }
        for lesson in UnitBLesson.allCases {
            for activity in UnitBContentV1.activities(for: lesson) {
                add(activity.id, .title) { activity.title(in: $0) }
                add(activity.id, .prose) { activity.detail(in: $0) }
                add(activity.id, activity.kind == .example ? .prose : .feedback) { activity.explanation(in: $0) }
                let two = activity.choices(in: .korean).count == 2
                for index in activity.choices(in: .korean).indices {
                    add("\(activity.id) \(index)", two ? .halfChoice : .choice) { activity.choices(in: $0)[index] }
                }
            }
        }
        for unit in TableCourseUnit.allCases {
            for activity in unit.lessons.flatMap({ unit.activities(for: $0) }) {
                add(activity.id, .title) { activity.title(in: $0) }
                add(activity.id, .prose) { activity.prompt(in: $0) }
                add(activity.id, activity.isExample ? .prose : .feedback) { activity.explanation(in: $0) }
                for index in 0..<activity.optionCount {
                    add("\(activity.id) \(index)", .choice) { activity.choices(in: $0)[index] }
                }
            }
        }
        for skill in CourseReviewSkill.allCases {
            for variant in 0..<CourseReviewContent.variantCount(for: skill) {
                guard let activity = CourseReviewContent.activity(for: skill, variant: variant) else { continue }
                add(activity.id, .title) { activity.title(in: $0) }
                add(activity.id, .prose) { activity.detail(in: $0) }
                add(activity.id, .feedback) { activity.explanation(in: $0) }
                for index in activity.choices(in: .korean).indices {
                    add("\(activity.id) \(index)", .choice) { activity.choices(in: $0)[index] }
                }
            }
        }
        return blocks
    }

    // MARK: - Measuring

    private struct Font {
        let descriptor: CTFontDescriptor
        func sized(_ size: CGFloat) -> CTFont { CTFontCreateWithFontDescriptor(descriptor, size, nil) }
    }

    private static func fonts() throws -> [Face: Font] {
        let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("../../../GlassTable/Resources").standardized
        var fonts: [Face: Font] = [:]
        for face in [Face.regular, .semibold, .bold] {
            let file = folder.appendingPathComponent("\(face.rawValue).otf")
            let found = CTFontManagerCreateFontDescriptorsFromURL(file as CFURL) as? [CTFontDescriptor]
            fonts[face] = Font(descriptor: try XCTUnwrap(found?.first, file.path))
        }
        return fonts
    }

    /// Words stay whole in both languages (`KO.wordJoined`), so a greedy fill gives the line count.
    private static func lines(_ text: String, font: CTFont, width limit: CGFloat) -> (count: Int, fill: Int) {
        func width(_ text: Substring) -> CGFloat {
            let line = CTLineCreateWithAttributedString(NSAttributedString(
                string: String(text), attributes: [kCTFontAttributeName as NSAttributedString.Key: font]))
            return CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
        }
        let space = width(" ")
        var count = 0, last: CGFloat = 0, widest: CGFloat = 1
        for paragraph in text.split(separator: "\n", omittingEmptySubsequences: false) {
            count += 1; last = 0
            for word in paragraph.split(separator: " ") {
                let next = width(word)
                if last > 0, last + space + next > limit { count += 1; widest = max(widest, last); last = next }
                else { last += (last > 0 ? space : 0) + next }
            }
            widest = max(widest, last)
        }
        return (count, Int(100 * last / widest))
    }
}
