// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import Foundation

/// D77: the five table felts. Each opens from saved mastery evidence that is visible from
/// the start, never by chance, purchase or chips. Which one is chosen is a device
/// preference kept outside the progress file, so nothing here is persisted.
public enum TableFelt: String, CaseIterable, Sendable {
    case green, midnight, slate, oxblood, plum

    /// Strong (능숙) skills the two mastery felts ask for.
    public static let slateSkills = 5
    public static let oxbloodSkills = 10

    public enum Condition: Equatable, Sendable {
        case fromStart
        case finishedUnitOne
        case strongSkills(Int)
        case finishedCoreCourse
    }

    public var condition: Condition {
        switch self {
        case .green: .fromStart
        case .midnight: .finishedUnitOne
        case .slate: .strongSkills(Self.slateSkills)
        case .oxblood: .strongSkills(Self.oxbloodSkills)
        case .plum: .finishedCoreCourse
        }
    }

    /// Surface, light and deep gradient stops, highlight line and rail, as 0xRRGGBB.
    public struct Shades: Equatable, Sendable {
        public let felt, light, deep, hairline, rail: UInt32

        /// The outline of a seat panel on the felt: the highlight 55% over the deep shade,
        /// which gives the original table's 0x487A64 within one step on 기본 초록.
        public var seatLine: UInt32 {
            func mix(_ shift: UInt32) -> UInt32 {
                let a = Double((hairline >> shift) & 0xFF), b = Double((deep >> shift) & 0xFF)
                return UInt32((a * 0.55 + b * 0.45).rounded())
            }
            return mix(16) << 16 | mix(8) << 8 | mix(0)
        }
    }

    public var shades: Shades {
        switch self {
        case .green: Shades(felt: 0x16694F, light: 0x20785B, deep: 0x104E3A, hairline: 0x759E86, rail: 0x14523E)
        case .midnight: Shades(felt: 0x1E4566, light: 0x2A5679, deep: 0x16344E, hairline: 0x7896B0, rail: 0x183A57)
        case .slate: Shades(felt: 0x34444A, light: 0x41545B, deep: 0x26343A, hairline: 0x8A9CA2, rail: 0x2B393F)
        case .oxblood: Shades(felt: 0x6A2C34, light: 0x7A3A42, deep: 0x4F1F26, hairline: 0xB48089, rail: 0x58232A)
        case .plum: Shades(felt: 0x4B3459, light: 0x5A4169, deep: 0x382644, hairline: 0x9D88AB, rail: 0x3F2B4B)
        }
    }

    public func title(in language: LearningLanguage) -> String {
        switch self {
        case .green: language.text("기본 초록", "Classic green")
        case .midnight: language.text("미드나이트", "Midnight")
        case .slate: language.text("슬레이트", "Slate")
        case .oxblood: language.text("옥스블러드", "Oxblood")
        case .plum: language.text("플럼", "Plum")
        }
    }

    /// What opens the felt, said the same way before and after it is open.
    public func requirement(in language: LearningLanguage) -> String {
        switch condition {
        case .fromStart: language.text("처음부터 쓸 수 있어요", "Open from the start")
        case .finishedUnitOne: language.text("1단원을 마치면 열려요", "Opens when you finish Unit 1")
        case .strongSkills(let count):
            language.text("기술 \(count)개가 능숙 이상이면 열려요", "Opens when \(count) skills reach Strong")
        case .finishedCoreCourse: language.text("핵심 과정을 모두 마치면 열려요", "Opens when you finish the core lessons")
        }
    }

    public func isUnlocked(in state: ProgressState) -> Bool {
        switch condition {
        case .fromStart: true
        case .finishedUnitOne: state.unitA?.phase == .finished
        case .strongSkills(let count): ProgressOverview.strongCount(in: state) >= count
        case .finishedCoreCourse: state.coreCourseFinished
        }
    }

    public static func unlocked(in state: ProgressState) -> [TableFelt] {
        allCases.filter { $0.isUnlocked(in: state) }
    }

    /// The felt to draw: the stored choice if it is still open, else 기본 초록.
    public static func resolved(_ stored: String?, in state: ProgressState) -> TableFelt {
        guard let stored, let felt = TableFelt(rawValue: stored), felt.isUnlocked(in: state) else { return .green }
        return felt
    }
}

public extension ProgressState {
    /// Unit A, Unit B and every core table unit are finished.
    var coreCourseFinished: Bool {
        unitA?.phase == .finished && unitB?.phase == .finished
            && TableCourseUnit.corePath.allSatisfy { progress(in: $0)?.phase == .finished }
    }
}

/// WCAG 2.x contrast between two 0xRRGGBB colours.
public enum ColorContrast {
    public static func ratio(_ a: UInt32, _ b: UInt32) -> Double {
        let (hi, lo) = (max(luminance(a), luminance(b)), min(luminance(a), luminance(b)))
        return (hi + 0.05) / (lo + 0.05)
    }

    static func luminance(_ hex: UInt32) -> Double {
        func channel(_ shift: UInt32) -> Double {
            let c = Double((hex >> shift) & 0xFF) / 255
            return c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(16) + 0.7152 * channel(8) + 0.0722 * channel(0)
    }
}
