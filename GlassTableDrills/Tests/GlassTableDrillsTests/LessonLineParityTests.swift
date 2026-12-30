// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import Foundation
@testable import GlassTableDrills
import XCTest

/// Every text of the lesson screens, and the names of the units and lessons (`LineParity`).
final class LessonLineParityTests: XCTestCase {
    private typealias Slot = LineParity.Slot
    private enum At {
        static let title = Slot(name: "title", face: .bold, size: 26, width: Slot.page)
        static let prose = Slot(name: "prose", face: .regular, size: 16, width: Slot.page)
        static let feedback = Slot(name: "feedback", face: .regular, size: 16, width: Slot.card)
        static let choice = Slot(name: "choice", face: .bold, size: 17, width: Slot.page)
        static let halfChoice = Slot(name: "half choice", face: .bold, size: 17, width: (Slot.page - 8) / 2, growth: 0.5)
        // The panel under a course question (`TableCourseEvidenceView`).
        static let seatName = Slot(name: "seat name", face: .semibold, size: 13, width: 80, growth: 0)
        static let seatDetail = Slot(name: "seat detail", face: .regular, size: 12, width: 80, growth: 0)
        static let factName = Slot(name: "fact name", face: .semibold, size: 14, width: Slot.card)
        static let fact = Slot(name: "fact", face: .regular, size: 14, width: Slot.card)
        static let chartName = Slot(name: "chart name", face: .semibold, size: 15, width: Slot.card)
        static let barsName = Slot(name: "bars name", face: .semibold, size: 16, width: Slot.card)
        /// Beside its share, "100%" at most.
        static let barName = Slot(name: "bar name", face: .regular, size: 14, width: Slot.card - 24 - 36)
    }

    func testLessonTextWrapsToTheSameNumberOfLinesInBothLanguages() throws {
        let parity = try Self.lessonTexts()
        XCTAssertGreaterThan(parity.blocks.count, 4_000)
        try parity.check("lessons", wide: 3)
    }

    /// A name stands on Learn's card and unit line, in the course list and on the result page.
    func testUnitAndLessonNamesFitTheirRowsInBothLanguages() throws {
        var parity = try LineParity()
        let electives = TableCourseUnit.allCases.map(LearnPathUnit.table).filter { !LearnPathUnit.path.contains($0) }
        for unit in LearnPathUnit.path + electives {
            if let number = unit.pathNumber {
                let line = { (language: LearningLanguage) in
                    language.text("\(number)단원 · ", "Unit \(number) · ") + unit.title(in: language)
                }
                // The heart takes 29 pt before the name; the gap and the count, in even digits, stand
                // behind it. English has the longer names, so its count sets the width.
                let count = parity.width("0 of 0 done".replacingOccurrences(of: "0", with: "\(unit.lessons.count)")
                    .replacingOccurrences(of: "1", with: "0"), .semibold, 15)
                parity.add(unit.id, Slot(name: "Learn unit", face: .semibold, size: 15, width: Slot.page - 29 - 8 - count), line)
                parity.add(unit.id, Slot(name: "course unit", face: .bold, size: 16, width: Slot.sheetCard - 13 - 8 - 52), line)
            }
            for lesson in unit.lessons {
                for slot in [Slot(name: "Learn card", face: .bold, size: 25, width: Slot.card),
                             Slot(name: "course row", face: .semibold, size: 15, width: Slot.sheetCard - 40),
                             Slot(name: "result", face: .bold, size: 26, width: Slot.sheet)] {
                    parity.add(lesson.id, slot) { lesson.title(in: $0) }
                }
                // On the Learn card before the lesson and on the finish page after it, in the same size.
                parity.add(lesson.id, Slot(name: "outcome", face: .regular, size: 16, width: Slot.card)) { lesson.outcome(in: $0) }
            }
        }
        XCTAssertGreaterThan(parity.blocks.count, 400)
        try parity.check("names", wide: 0)
    }

    /// "2을" and "13가" read wrong aloud, so each particle after a digit, a Latin letter or a %
    /// has to follow the reading of what stands before it.
    func testParticlesFollowTheReadingOfDigitsAndLetters() throws {
        let pattern = try NSRegularExpression(
            pattern: "([0-9A-Za-z%]+)(은|는|이|가|을|를|과|와|으로|로|이에요|예요)(?![가-힣])")
        var wrong: Set<String> = []
        for block in try Self.lessonTexts().blocks {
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

    private static func lessonTexts() throws -> LineParity {
        var parity = try LineParity()
        for unit in UnitALesson.allCases {
            for activity in UnitAContentV1.activities(for: unit) {
                parity.add(activity.id, At.title) { activity.title(in: $0) }
                parity.add(activity.id, At.prose) { activity.body(in: $0) }
                let two = activity.choices.count == 2
                for index in activity.choices.indices {
                    parity.add("\(activity.id) \(index)", two ? At.halfChoice : At.choice) { activity.options(in: $0)[index] }
                    parity.add("\(activity.id) \(index)", At.feedback) { activity.feedback(in: $0, for: index) }
                }
            }
        }
        for lesson in UnitBLesson.allCases {
            for activity in UnitBContentV1.activities(for: lesson) {
                parity.add(activity.id, At.title) { activity.title(in: $0) }
                parity.add(activity.id, At.prose) { activity.detail(in: $0) }
                parity.add(activity.id, activity.kind == .example ? At.prose : At.feedback) { activity.explanation(in: $0) }
                let two = activity.choices(in: .korean).count == 2
                for index in activity.choices(in: .korean).indices {
                    parity.add("\(activity.id) \(index)", two ? At.halfChoice : At.choice) { activity.choices(in: $0)[index] }
                }
            }
        }
        for unit in TableCourseUnit.allCases {
            for activity in unit.lessons.flatMap({ unit.activities(for: $0) }) {
                parity.add(activity.id, At.title) { activity.title(in: $0) }
                parity.add(activity.id, At.prose) { activity.prompt(in: $0) }
                parity.add(activity.id, activity.isExample ? At.prose : At.feedback) { activity.explanation(in: $0) }
                for index in 0..<activity.optionCount {
                    parity.add("\(activity.id) \(index)", At.choice) { activity.choices(in: $0)[index] }
                }
                for panel in [activity.evidence, activity.revealedEvidence].compactMap({ $0 }) {
                    for seat in panel.seats {
                        parity.add(activity.id, At.seatName) { seat.label.text(in: $0) }
                        parity.add(activity.id, At.seatDetail) { seat.detail?.text(in: $0) }
                    }
                    for row in panel.rows {
                        parity.add(activity.id, At.factName) { row.label.text(in: $0) }
                        parity.add(activity.id, At.fact) { row.value.text(in: $0) }
                    }
                    parity.add(activity.id, At.chartName) { panel.chart?.title.text(in: $0) }
                    for bars in panel.distributions {
                        parity.add(activity.id, At.barsName) { bars.title.text(in: $0) }
                        for band in bars.bands { parity.add(activity.id, At.barName) { band.label.text(in: $0) } }
                    }
                }
            }
        }
        for skill in CourseReviewSkill.allCases {
            for variant in 0..<CourseReviewContent.variantCount(for: skill) {
                guard let activity = CourseReviewContent.activity(for: skill, variant: variant) else { continue }
                parity.add(activity.id, At.title) { activity.title(in: $0) }
                parity.add(activity.id, At.prose) { activity.detail(in: $0) }
                parity.add(activity.id, At.feedback) { activity.explanation(in: $0) }
                for index in activity.choices(in: .korean).indices {
                    parity.add("\(activity.id) \(index)", At.choice) { activity.choices(in: $0)[index] }
                }
            }
        }
        return parity
    }
}
