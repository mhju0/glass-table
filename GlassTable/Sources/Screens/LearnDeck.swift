// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import SwiftUI
import GlassTableEngine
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

    /// Two face cards for decoration, fixed per lesson so a card looks the same each visit.
    static func art(_ card: LearnPathCard, unit number: Int) -> [Card] {
        let seed = number * 7 + card.number * 3
        let first = Card(rank: 2 + seed % 13, suit: (number + 1) % 4)
        let second = Card(rank: 2 + (seed * 5 + 4) % 13, suit: (number + card.number) % 4)
        return [first, second == first ? Card(rank: 2 + (first.rank - 1) % 13, suit: first.suit) : second]
    }
}

// MARK: - Deck

/// The current unit's lessons as a row of large cards. It opens on the current lesson;
/// finished lessons sit to the left and locked ones peek in from the right.
struct LearnDeck: View {
    @Environment(\.learningLanguage) private var language
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let row: LearnPathUnitRow
    @Binding var focusedID: String?
    let onOpen: (LearnPathCard) -> Void
    /// Amber marks only the next action: off while a separate next-step card leads.
    var leadsNextAction = true
    @State private var width: CGFloat = 0

    private var cardWidth: CGFloat {
        max(0, min(width * (dynamicTypeSize.isAccessibilitySize ? 0.83 : 0.76), 360))
    }
    private var focused: LearnPathCard? { row.cards.first { $0.id == focusedID } }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: GT.Space.related) {
                ForEach(row.cards) { card in
                    LessonDeckCard(card: card, count: row.cards.count, unitNumber: row.number,
                                   focused: card.id == focusedID, leadsNextAction: leadsNextAction) { onOpen(card) }
                        .frame(width: cardWidth)
                        .frame(maxHeight: dynamicTypeSize.isAccessibilitySize ? nil : .infinity, alignment: .top)
                        .id(card.id)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            // Room for the raised edge under each card.
            .padding(.bottom, 6)
            .scrollTargetLayout()
        }
        .contentMargins(.horizontal, max(0, (width - cardWidth) / 2), for: .scrollContent)
        .scrollTargetBehavior(.viewAligned)
        .scrollPosition(id: $focusedID, anchor: .center)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        // One element for VoiceOver: swipe up or down to move, double-tap to open.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(language.text("이 단원의 레슨", "Lessons in this unit"))
        .accessibilityValue(focused.map(spoken) ?? "")
        .accessibilityHint(hint)
        .accessibilityAddTraits(focused?.opens == true ? .isButton : [])
        .accessibilityAdjustableAction { direction in
            guard let index = row.cards.firstIndex(where: { $0.id == focusedID }) else { return }
            let next = direction == .increment ? index + 1 : index - 1
            guard row.cards.indices.contains(next) else { return }
            withAnimation(reduceMotion ? nil : GT.Motion.change) { focusedID = row.cards[next].id }
        }
        .accessibilityAction {
            if let focused, focused.opens { onOpen(focused) }
        }
        .accessibilityIdentifier("learn-deck")
    }

    private func spoken(_ card: LearnPathCard) -> String {
        var parts = [LearnPathCopy.lessonPosition(card, of: row.cards.count, language),
                     card.lesson.title(in: language),
                     LearnPathCopy.status(card.status, language)]
        if card.lesson.isUnitCheck { parts.append(LearnPathCopy.unitCheck(language)) }
        parts.append(LearnPathCopy.questions(card.lesson.questionCount, language))
        return parts.joined(separator: ", ")
    }

    private var hint: String {
        let move = language.text("위아래로 쓸면 다른 레슨이 보여요.", "Swipe up or down for other lessons.")
        guard let focused, let action = LearnPathCopy.action(focused, language) else { return move }
        return language.text("두 번 탭: \(action). ", "Double-tap: \(action). ") + move
    }
}

private struct LessonDeckCard: View {
    @Environment(\.learningLanguage) private var language
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let card: LearnPathCard
    let count: Int
    let unitNumber: Int
    let focused: Bool
    let leadsNextAction: Bool
    let open: () -> Void

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: GT.Radius.panel, style: .continuous) }
    private var leads: Bool { card.status == .current || card.status == .started }

    var body: some View {
        Group {
            if card.opens {
                Button(action: open) { face }.buttonStyle(GTPress())
            } else {
                face
            }
        }
        .scaleEffect(focused ? 1 : 0.94)
        .animation(reduceMotion ? nil : GT.Motion.change, value: focused)
    }

    private var face: some View {
        VStack(alignment: .leading, spacing: GT.Space.related) {
            HStack(alignment: .firstTextBaseline, spacing: GT.Space.compact) {
                Text(LearnPathCopy.lessonPosition(card, of: count, language).uppercased())
                    .font(GT.semibold(12))
                    .foregroundStyle(GT.inkSecondary)
                Spacer(minLength: 0)
                badge
            }
            Text(LearnPathCopy.keepingLastWords(card.lesson.title(in: language), dynamicTypeSize))
                .font(GT.title(22))
                .foregroundStyle(GT.ink)
                .fixedSize(horizontal: false, vertical: true)
            if !dynamicTypeSize.isAccessibilitySize {
                art
            }
            Text(LearnPathCopy.questions(card.lesson.questionCount, language))
                .font(GT.body(14))
                .foregroundStyle(GT.inkSecondary)
            if !dynamicTypeSize.isAccessibilitySize {
                Spacer(minLength: 0)
            }
            actionFace
        }
        .multilineTextAlignment(.leading)
        .padding(GT.Space.card)
        .frame(maxWidth: .infinity, maxHeight: dynamicTypeSize.isAccessibilitySize ? nil : .infinity,
               alignment: .topLeading)
        .background(card.status == .locked ? GT.felt : GT.glass, in: shape)
        .overlay(shape.strokeBorder(leads ? GT.actionEdge : GT.borderStrong, lineWidth: leads ? 1.5 : 1))
        .background(shape.fill(leads ? GT.actionEdge : GT.border).offset(y: 5))
        .contentShape(shape)
    }

    @ViewBuilder private var badge: some View {
        if card.lesson.isUnitCheck {
            Label(LearnPathCopy.unitCheck(language), systemImage: "star.fill")
                .font(GT.semibold(12)).foregroundStyle(GT.cta)
        } else if card.status == .done {
            Label(LearnPathCopy.status(.done, language), systemImage: "checkmark")
                .font(GT.semibold(12)).foregroundStyle(GT.green)
        } else if card.status == .started {
            Text(LearnPathCopy.status(.started, language)).font(GT.semibold(12)).foregroundStyle(GT.cta)
        }
    }

    private var art: some View {
        let cards = LearnPathCopy.art(card, unit: unitNumber)
        return HStack(spacing: -12) {
            PlayingCardView(card: cards[0], size: 54, faceDown: card.status == .locked)
                .rotationEffect(.degrees(-6))
            PlayingCardView(card: cards[1], size: 54, faceDown: card.status == .locked)
                .rotationEffect(.degrees(6))
        }
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
    }

    @ViewBuilder private var actionFace: some View {
        let control = RoundedRectangle(cornerRadius: GT.Radius.control, style: .continuous)
        if let action = LearnPathCopy.action(card, language) {
            let filled = leads && leadsNextAction
            Text(action)
                .font(GT.title(GT.Typography.buttonSize))
                .foregroundStyle(filled ? GT.actionInk : GT.ink)
                .multilineTextAlignment(.center)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, minHeight: 50)
                .background(filled ? GT.actionFill : GT.surface, in: control)
                .overlay(control.strokeBorder(filled ? GT.actionEdge : GT.borderStrong, lineWidth: 1))
                .background(control.fill(filled ? GT.actionEdge : GT.border).offset(y: 3))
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

/// The unit's lessons fanned out like a hand of cards. The card the deck shows rises out
/// of the fan. Tapping the hand opens the whole course.
struct LessonHand: View {
    @Environment(\.learningLanguage) private var language
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let row: LearnPathUnitRow
    let focusedID: String?
    let onOpenCourse: () -> Void

    private static let cardWidth: CGFloat = 34
    private static let fanWidth: CGFloat = 280

    var body: some View {
        Button(action: onOpenCourse) {
            VStack(spacing: GT.Space.compact) {
                fan
                Text(language.text("이번 단원의 핸드 · 눌러서 전체 보기", "Your hand for this unit · tap to see all"))
                    .font(GT.body(13))
                    .foregroundStyle(GT.onFeltSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(GTPress())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(language.text("이번 단원의 핸드", "Your hand for this unit"))
        .accessibilityValue(summary)
        .accessibilityHint(language.text("전체 과정을 열어요.", "Opens your whole course."))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("learn-hand")
    }

    private var fan: some View {
        let count = row.cards.count
        let middle = Double(count - 1) / 2
        let step = count > 1 ? min(7, 50 / Double(count - 1)) : 0
        let spacing = count > 1
            ? min(-6, (Self.fanWidth - Self.cardWidth * CGFloat(count)) / CGFloat(count - 1)) : 0
        return HStack(spacing: spacing) {
            ForEach(Array(row.cards.enumerated()), id: \.element.id) { index, card in
                let offset = Double(index) - middle
                let raised = card.id == focusedID
                LessonMiniCard(card: card, width: Self.cardWidth)
                    .overlay {
                        if raised {
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .strokeBorder(GT.ink, lineWidth: 2)
                                .padding(-3)
                        }
                    }
                    .rotationEffect(.degrees(offset * step), anchor: .bottom)
                    .offset(y: abs(offset) * abs(offset) * 0.5 + (raised ? -12 : 0))
                    .zIndex(raised ? 1 : 0)
            }
        }
        .padding(.top, 16)
        // The outer cards sit lower on the arc and their rotated corners dip further.
        .padding(.bottom, 4 + CGFloat(middle * middle * 0.5)
                 + Self.cardWidth * 1.36 * CGFloat(sin(step * middle * .pi / 180)) / 2)
        .animation(reduceMotion ? nil : GT.Motion.change, value: focusedID)
    }

    private var summary: String {
        let done = row.scoredCount
        var parts = [language.text("\(row.cards.count)개 중 \(done)개 완료", "\(done) of \(row.cards.count) done")]
        if let current = row.cards.first(where: { $0.status == .current }) {
            parts.append(language.text("지금 레슨 \(current.number)", "current lesson \(current.number)"))
        }
        return parts.joined(separator: ", ")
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

    private var summary: String {
        let units = path.units.count
        let lessons = "\(path.scoredLessonCount)/\(path.lessonCount)"
        if path.isComplete {
            return language.text("\(units)단원 모두 완료 · 레슨 \(lessons)", "All \(units) units done · \(lessons) lessons")
        }
        let unit = path.currentUnitIndex + 1
        return language.text("\(units)단원 중 \(unit)단원 · 레슨 \(lessons) 완료",
                             "Unit \(unit) of \(units) · \(lessons) lessons done")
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
                    Image(systemName: "lock.fill").font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(GT.inkSecondary)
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
            FlowRow(spacing: GT.Space.compact) {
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
        if card.opens {
            Button { onOpen(card) } label: { LessonMiniCard(card: card, width: 44) }
                .buttonStyle(GTPress())
                .accessibilityLabel(label)
                .accessibilityValue(value)
                .accessibilityHint(LearnPathCopy.action(card, language) ?? "")
                .accessibilityIdentifier("course-lesson-\(card.id)")
        } else {
            LessonMiniCard(card: card, width: 44)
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
