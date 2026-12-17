// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import SwiftUI
import GlassTableDrills

/// Words shared by the deck, the hand and the course sheet.
enum LearnPathCopy {
    private static let suits = ["suit.spade.fill", "suit.heart.fill", "suit.diamond.fill", "suit.club.fill"]

    static func suitSymbol(unit number: Int) -> String { suits[(number - 1) % suits.count] }

    static func suitInk(unit number: Int) -> Color {
        let suit = (number - 1) % suits.count
        return suit == 1 || suit == 2 ? GT.suitRed : GT.onFelt
    }

    static func unitLine(_ row: LearnPathUnitRow, _ language: LearningLanguage) -> String {
        language.text("\(row.number)단원 · ", "Unit \(row.number) · ") + row.unit.title(in: language)
    }

    static func lessonPosition(_ card: LearnPathCard, of count: Int, _ language: LearningLanguage) -> String {
        language.text("레슨 \(card.number) / \(count)", "Lesson \(card.number) of \(count)")
    }

    static func questions(_ count: Int, _ language: LearningLanguage) -> String {
        language.text("문제 \(count)개", count == 1 ? "1 question" : "\(count) questions")
    }

    /// "약 3분": about 45 seconds a question, rounded up to whole minutes.
    static func minutes(_ lesson: LearnPathLesson, _ language: LearningLanguage) -> String {
        language.text("약 \(lesson.estimatedMinutes)분", "About \(lesson.estimatedMinutes) min")
    }

    /// "끝나면: …" before a lesson starts (D73).
    static func afterThis(_ lesson: LearnPathLesson, _ language: LearningLanguage) -> String? {
        let outcome = lesson.outcome(in: language)
        return outcome.isEmpty ? nil : language.text("끝나면: \(outcome)", "After this: \(outcome)")
    }

    static func status(_ status: LearnLessonStatus, _ language: LearningLanguage) -> String {
        switch status {
        case .done: language.text("완료", "Done")
        case .current: language.text("지금 할 레슨", "Current lesson")
        case .started: language.text("진행 중", "In progress")
        case .locked: language.text("잠김", "Locked")
        }
    }

    static func unitCheck(_ language: LearningLanguage) -> String {
        language.text("단원 확인", "Unit check")
    }

    /// The card's one action, or `nil` when it opens nothing.
    static func action(_ card: LearnPathCard, _ language: LearningLanguage) -> String? {
        switch card.destination {
        case nil:
            return nil
        case .unit where card.status == .done, .lessonResult:
            return language.text("결과 보기", "View results")
        case .unit:
            return card.resumes ? language.text("이어서", "Continue") : language.text("시작", "Start")
        case .review(.lesson):
            return language.text("이 레슨 복습", "Practice this lesson")
        case .review:
            return language.text("이 단원 복습", "Review this unit")
        }
    }

    /// Keeps short trailing phrases together at standard sizes. Larger text needs every word break.
    static func keepingLastWords(_ title: String, _ size: DynamicTypeSize) -> String {
        guard !size.isAccessibilitySize else { return title }
        let count = 3
        var words = title.split(separator: " ", omittingEmptySubsequences: false).map(String.init)
        guard words.count > count else { return title }
        let tail = words.suffix(count).joined(separator: "\u{00A0}")
        words.removeLast(count)
        return (words + [tail]).joined(separator: " ")
    }
}

// MARK: - Current lesson

struct CurrentLessonCard: View {
    @Environment(\.learningLanguage) private var language
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let card: LearnPathCard
    let count: Int
    let leadsNextAction: Bool
    let open: () -> Void

    private var spoken: String {
        var parts = [LearnPathCopy.lessonPosition(card, of: count, language),
                     card.lesson.title(in: language),
                     LearnPathCopy.status(card.status, language)]
        if card.lesson.isUnitCheck { parts.append(LearnPathCopy.unitCheck(language)) }
        parts.append(LearnPathCopy.questions(card.lesson.questionCount, language))
        parts.append(LearnPathCopy.minutes(card.lesson, language))
        if showsOutcome, let after = LearnPathCopy.afterThis(card.lesson, language) { parts.append(after) }
        return parts.joined(separator: ", ")
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: GT.Radius.panel, style: .continuous) }
    private var showsOutcome: Bool { card.status == .current || card.status == .started }
    private var emphasized: Bool { leadsNextAction && (card.status == .current || card.status == .started) }

    var body: some View {
        Button(action: open) { face }
            .buttonStyle(GTPress())
            .accessibilityLabel(LearnPathCopy.action(card, language) ?? card.lesson.title(in: language))
            .accessibilityValue(spoken)
            .accessibilityIdentifier("learn-deck")
    }

    private var face: some View {
        VStack(alignment: .leading, spacing: GT.Space.related) {
            Text(LearnPathCopy.keepingLastWords(card.lesson.title(in: language), dynamicTypeSize))
                .font(GT.title(emphasized ? 25 : 20))
                .foregroundStyle(GT.ink)
                .fixedSize(horizontal: false, vertical: true)
            let outcome = card.lesson.outcome(in: language)
            if showsOutcome, !outcome.isEmpty {
                Text(outcome)
                    .font(GT.body(16))
                    .foregroundStyle(GT.ink)
                    .lineSpacing(GT.Typography.bodyLineSpacing)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("learn-lesson-outcome")
            }
            if dynamicTypeSize.isAccessibilitySize { actionFace }
            VStack(alignment: .leading, spacing: 4) {
                let position = LearnPathCopy.lessonPosition(card, of: count, language)
                let questions = LearnPathCopy.questions(card.lesson.questionCount, language)
                let minutes = LearnPathCopy.minutes(card.lesson, language)
                ViewThatFits(in: .horizontal) {
                    Text("\(position) · \(questions) · \(minutes)").fixedSize()
                    VStack(alignment: .leading, spacing: 4) {
                        Text(position)
                        ViewThatFits(in: .horizontal) {
                            Text("\(questions) · \(minutes)").fixedSize()
                            VStack(alignment: .leading, spacing: 4) {
                                Text(questions)
                                Text(minutes)
                            }
                        }
                    }
                }
                    .font(GT.body(14).monospacedDigit())
                    .foregroundStyle(GT.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                badge
            }
            if !dynamicTypeSize.isAccessibilitySize { actionFace }
        }
        .multilineTextAlignment(.leading)
        .padding(GT.Space.card)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(card.status == .locked ? GT.felt : GT.glass, in: shape)
        .overlay(shape.strokeBorder(GT.borderStrong, lineWidth: 1))
        .contentShape(shape)
    }

    @ViewBuilder private var badge: some View {
        if card.lesson.isUnitCheck {
            Label(LearnPathCopy.unitCheck(language), systemImage: "star.fill")
                .font(GT.semibold(12)).foregroundStyle(GT.inkSecondary)
        } else if card.status == .done {
            Label(LearnPathCopy.status(.done, language), systemImage: "checkmark")
                .font(GT.semibold(12)).foregroundStyle(GT.green)
        } else if card.status == .started {
            Text(LearnPathCopy.status(.started, language)).font(GT.semibold(12)).foregroundStyle(GT.inkSecondary)
        }
    }

    @ViewBuilder private var actionFace: some View {
        let control = RoundedRectangle(cornerRadius: GT.Radius.control, style: .continuous)
        if let action = LearnPathCopy.action(card, language) {
            let filled = emphasized
            Text(action)
                .font(GT.title(GT.Typography.buttonSize))
                .foregroundStyle(filled ? GT.actionInk : GT.ink)
                .multilineTextAlignment(.center)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, minHeight: 50)
                .background(filled ? GT.actionFill : GT.surface, in: control)
                .overlay(control.strokeBorder(filled ? GT.actionEdge : GT.borderStrong, lineWidth: 1))
                .background {
                    if filled { control.fill(GT.actionEdge).offset(y: 3) }
                }
        } else if card.status == .locked {
            Label(language.text("앞 레슨을 마치면 열려요", "Opens after the lessons before it"),
                  systemImage: "lock.fill")
                .font(GT.semibold(14))
                .foregroundStyle(GT.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 50)
        }
    }
}

// MARK: - Hand

/// A lesson as a small playing card: green and ticked once done, gold for the current
/// lesson, beige while locked. The unit check shows a star. Fixed size, like card faces.
struct LessonMiniCard: View {
    let card: LearnPathCard
    var width: CGFloat = 34

    private var height: CGFloat { width * 1.36 }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: max(4, PlayingCardView.cornerRadius(for: height)),
                                     style: .continuous)
        ZStack {
            shape.fill(fill)
            shape.strokeBorder(edge, lineWidth: card.status == .started ? 2 : 1)
            glyph
        }
        .frame(width: width, height: height)
    }

    private var fill: Color {
        switch card.status {
        case .done: GT.tableFelt
        case .current: GT.actionFill
        case .started, .locked: GT.progressTrack
        }
    }

    private var edge: Color {
        switch card.status {
        case .done: GT.tableFeltDeep
        case .current, .started: GT.actionEdge
        case .locked: GT.border
        }
    }

    @ViewBuilder private var glyph: some View {
        let ink: Color = switch card.status {
        case .done: GT.onTable
        case .current: GT.actionInk
        case .started, .locked: GT.inkSecondary
        }
        if card.status == .done {
            Image(systemName: "checkmark").font(.system(size: width * 0.36, weight: .bold)).foregroundStyle(ink)
        } else if card.lesson.isUnitCheck {
            Image(systemName: "star.fill").font(.system(size: width * 0.34, weight: .semibold)).foregroundStyle(ink)
        } else {
            Text(verbatim: "\(card.number)").font(GT.fixed(width * 0.4)).foregroundStyle(ink)
        }
    }
}

// MARK: - Course sheet

/// Every unit of the path as a row of small cards. Finished lessons and the current one
/// open; locked ones only show where they are.
struct CourseSheet: View {
    @Environment(\.learningLanguage) private var language
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.dismiss) private var dismiss
    let path: LearnPath
    let onOpen: (LearnPathCard) -> Void
    let onOpenResults: (LearnPathUnit) -> Void

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: GT.Space.related) {
                    ForEach(path.units) { unitRow($0).id($0.id) }
                }
                .padding(GT.Space.sheet)
            }
            .accessibilityIdentifier("course-sheet")
            .onAppear { proxy.scrollTo(path.currentUnit.id, anchor: .center) }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            header
                .padding(.horizontal, GT.Space.sheet)
                .padding(.vertical, GT.Space.related)
                .background(GT.sheet)
        }
        .presentationDetents([.large])
        .presentationCornerRadius(GT.Radius.panel)
        .presentationBackground(GT.sheet)
        .gtSheetSurface()
    }

    private var header: some View {
        HStack(alignment: .top, spacing: GT.Space.related) {
            VStack(alignment: .leading, spacing: 4) {
                Text(language.text("내 과정", "Your course"))
                    .font(GT.title(26)).foregroundStyle(GT.ink)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("course-sheet-title")
                Text(summary)
                    .font(GT.body(14)).foregroundStyle(GT.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            ChromeButton.close { dismiss() }
                .accessibilityIdentifier("course-sheet-close")
        }
        .padding(.bottom, GT.Space.compact)
    }

    /// "1단원 2/5": progress counts the unit in hand, not the whole path (F06).
    private var summary: String {
        let units = path.units.count
        if path.isComplete {
            return language.text("\(units)단원 모두 완료", "All \(units) units done")
        }
        let row = path.currentUnit
        return language.text("\(row.number)단원 \(row.scoredCount)/\(row.cards.count) · 전체 \(units)단원",
                             "Unit \(row.number) · \(row.scoredCount)/\(row.cards.count) · \(units) units")
    }

    /// Why a locked unit is closed: the unit before it comes first.
    private func lockReason(_ row: LearnPathUnitRow) -> String {
        language.text("\(row.number - 1)단원을 마치면 열려요", "Opens after Unit \(row.number - 1)")
    }

    private func unitRow(_ row: LearnPathUnitRow) -> some View {
        let current = row.id == path.currentUnit.id && !path.isComplete
        let shape = RoundedRectangle(cornerRadius: GT.Radius.panel, style: .continuous)
        return VStack(alignment: .leading, spacing: GT.Space.related) {
            HStack(alignment: .firstTextBaseline, spacing: GT.Space.compact) {
                Image(systemName: LearnPathCopy.suitSymbol(unit: row.number))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(row.isLocked ? GT.inkSecondary : LearnPathCopy.suitInk(unit: row.number))
                Text(LearnPathCopy.keepingLastWords(LearnPathCopy.unitLine(row, language), dynamicTypeSize))
                    .font(GT.title(16))
                    .foregroundStyle(row.isLocked ? GT.inkSecondary : GT.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: GT.Space.compact)
                if row.isLocked {
                    Text(language.text("레슨 \(row.cards.count)개", "\(row.cards.count) lessons"))
                        .font(GT.semibold(13)).foregroundStyle(GT.inkSecondary)
                } else {
                    Text(verbatim: "\(row.scoredCount) / \(row.cards.count)")
                        .font(GT.semibold(14).monospacedDigit()).foregroundStyle(GT.inkSecondary)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(LearnPathCopy.unitLine(row, language))
            .accessibilityValue(row.isLocked ? LearnPathCopy.status(.locked, language)
                                : language.text("\(row.cards.count)개 중 \(row.scoredCount)개 완료",
                                                "\(row.scoredCount) of \(row.cards.count) done"))
            .accessibilityAddTraits(.isHeader)
            if row.isLocked {
                Label(lockReason(row), systemImage: "lock.fill")
                    .font(GT.semibold(13)).foregroundStyle(GT.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("course-lock-\(row.id)")
            }
            VStack(alignment: .leading, spacing: 0) {
                ForEach(row.cards) { lesson($0, count: row.cards.count) }
            }
            if row.doneCount == row.cards.count {
                Button(language.text("결과 보기", "View results")) { onOpenResults(row.unit) }
                    .buttonStyle(GTOutlinedAction())
                    .accessibilityLabel(language.text("\(row.unit.title(in: language)) 결과 보기",
                                                      "View results for \(row.unit.title(in: language))"))
                    .accessibilityIdentifier("course-results-\(row.id)")
            }
        }
        .padding(GT.Space.card)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(row.isLocked ? GT.felt : GT.glass, in: shape)
        .overlay(shape.strokeBorder(current ? GT.actionEdge : GT.border, lineWidth: current ? 2 : 1))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("course-unit-\(row.id)")
    }

    @ViewBuilder private func lesson(_ card: LearnPathCard, count: Int) -> some View {
        let label = LearnPathCopy.lessonPosition(card, of: count, language) + ", " + card.lesson.title(in: language)
        let value = LearnPathCopy.status(card.status, language)
            + (card.lesson.isUnitCheck ? ", " + LearnPathCopy.unitCheck(language) : "")
        let line = HStack(spacing: GT.Space.related) {
            LessonMiniCard(card: card, width: 28)
            Text(card.lesson.title(in: language))
                .font(card.status == .current ? GT.semibold(15) : GT.body(15))
                .foregroundStyle(card.status == .locked ? GT.inkSecondary : GT.ink)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
        if card.opens {
            Button { onOpen(card) } label: { line }
                .buttonStyle(GTPress())
                .accessibilityLabel(label)
                .accessibilityValue(value)
                .accessibilityHint(LearnPathCopy.action(card, language) ?? "")
                .accessibilityIdentifier("course-lesson-\(card.id)")
        } else {
            line
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(label)
                .accessibilityValue(value)
                .accessibilityIdentifier("course-lesson-\(card.id)")
        }
    }
}

struct LearnLessonResult: View {
    @Environment(\.learningLanguage) private var language
    @Environment(\.dismiss) private var dismiss
    let lesson: LearnPathLesson
    let result: LearnLessonScore

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: GT.Space.related) {
                Text(lesson.title(in: language))
                    .font(GT.title(26)).foregroundStyle(GT.ink)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("learn-lesson-result-title")
                Text(lesson == .unitB(.pairComparison)
                     ? language.text("이전 최고 기록 \(result.firstRight)/\(result.questionCount)",
                                     "Previous best \(result.firstRight)/\(result.questionCount)")
                     : language.text("첫 답변 \(result.firstRight)/\(result.questionCount)",
                                     "First answers \(result.firstRight)/\(result.questionCount)"))
                if result.retryCount > 0 {
                    Text(language.text("정정 \(result.retryRight) / \(result.retryCount)",
                                       "Corrections \(result.retryRight) / \(result.retryCount)"))
                }
            }
            .font(GT.body(16)).foregroundStyle(GT.inkSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(GT.Space.sheet)
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            ChromeButton.close { dismiss() }
                .accessibilityIdentifier("learn-lesson-result-close")
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.horizontal, GT.Space.sheet)
                .padding(.vertical, GT.Space.related)
                .background(GT.sheet)
        }
        .presentationDetents([.large])
        .presentationBackground(GT.sheet)
        .gtSheetSurface()
    }
}
