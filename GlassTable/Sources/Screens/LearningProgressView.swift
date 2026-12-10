// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import SwiftUI
import GlassTableDrills

/// Pages Learn pushes (owner, 2026-12-02: Learn and Progress share one tab).
enum LearnRoute: Hashable {
    /// 기록: one screen with three segments (F18).
    case progress
    case lessonResults
    /// 선택 공부: the optional reviews, electives and older practice.
    case study
    /// 오늘의 한 판 (D78).
    case daily(DayKey)
}

/// The words for `LearnNextStep`, shared by Learn and Progress so both name the same
/// thing. Every label opens exactly what it names.
struct NextStepCopy {
    let title: String
    let detail: String
    let action: String
    let id: String

    static func primary(_ primary: LearnNextStep.Primary, path: LearnPath, state: ProgressState,
                        language: LearningLanguage) -> NextStepCopy {
        switch primary {
        case .resumeOpening:
            let explored = state.pendingFirstLesson?.exploredCount ?? 0
            return .init(title: language.text("시작 안내 이어서 보기", "Continue the opening guide"),
                         detail: language.text("예시 \(explored)/5개를 살펴봤어요. 저장한 카드에서 이어가요.",
                                               "\(explored)/5 examples explored. Resume with your saved cards."),
                         action: language.text("이어서", "Continue"), id: "learn-resume-opening")
        case .resumeCourseReview(let scope):
            return .init(title: language.text("복습 이어서 풀기", "Resume your review"),
                         detail: scope.title(in: language),
                         action: language.text("이어서", "Continue"), id: "learn-review")
        case .resumeSkillReview:
            return .init(title: language.text("기술 복습 이어서 풀기", "Resume your skill review"),
                         detail: language.text("하던 문제에서 이어가요.", "Pick up at the question you left."),
                         action: language.text("이어서", "Continue"), id: "learn-review")
        case .resumeLesson(let lesson):
            return .init(title: lesson.title(in: language), detail: lesson.unit.title(in: language),
                         action: language.text("이어서", "Continue"), id: "learn-resume-course-lesson")
        case .resumePairLesson:
            return .init(title: language.text("원 페어 비교 이어서 풀기", "Continue comparing one-pair hands"),
                         detail: language.text("하던 패에서 이어가요.", "Resume with your saved hand."),
                         action: language.text("이어서", "Continue"), id: "learn-resume-pair-lesson")
        case .resumePairFollowUp(let kind), .pairFollowUp(let kind):
            let resumed = if case .resumePairFollowUp = primary { true } else { false }
            let fresh = kind == .fresh
            return .init(title: fresh ? language.text("새 패로 연습", "Try a fresh hand")
                                      : language.text("원 페어 복습", "One-pair review"),
                         detail: fresh ? language.text("힌트 없이 원 페어를 비교해요.", "Find the higher pair on a new deal.")
                                       : language.text("새 패에서 더 높은 페어를 찾아요.", "Find the higher pair on a new deal."),
                         action: resumed ? language.text("이어서", "Continue") : language.text("풀기", "Try it"),
                         id: fresh ? "learn-pair-fresh" : "learn-pair-review")
        case .freshQuestions(let count):
            return .init(title: language.text("새 문제 \(count)개", count == 1 ? "1 fresh question" : "\(count) fresh questions"),
                         detail: language.text("전에 배운 내용을 새 패로 확인해요.",
                                               "Revisit earlier lessons on new hands."),
                         action: language.text("풀기", "Start"), id: "learn-fresh-questions")
        case .lesson:
            let card = path.currentUnit.cards.first { $0.status == .current || $0.status == .started }
            let started = card?.resumes == true
            return .init(title: card?.lesson.title(in: language) ?? path.currentUnit.unit.title(in: language),
                         detail: LearnPathCopy.unitLine(path.currentUnit, language),
                         action: started ? language.text("이어서", "Continue") : language.text("시작", "Start"),
                         id: "learn-next-lesson")
        case .courseComplete:
            return .init(title: language.text("플레이로 이동", "Go to Play"),
                         detail: language.text("추천 과정을 마쳤어요. 배운 것을 테이블에서 써 봐요.",
                                               "You finished the course. Use it at the table."),
                         action: language.text("플레이", "Play"), id: "learn-next-play")
        }
    }

    static func secondary(_ item: LearnNextStep.Secondary, language: LearningLanguage) -> (title: String, id: String) {
        switch item {
        case .reviewResults:
            (language.text("복습 결과 보기", "View review results"), "learn-review-results")
        case .skillReviewResults:
            (language.text("기술 복습 결과 보기", "View skill review results"), "learn-skill-review-results")
        case .skillReview(let count):
            (language.text("기술 복습 \(count)개", count == 1 ? "1 skill to review" : "\(count) skills to review"),
             "learn-skill-review")
        case .missedTopics(let count):
            (language.text("놓친 주제 다시 풀기 · \(count)개", "Practice missed topics · \(count)"), "learn-missed-topics")
        }
    }

    static func opens(_ day: DayKey, today: DayKey, language: LearningLanguage) -> String {
        if today.daysBetween(day, calendar: Calendar(identifier: .gregorian)) == 1 {
            return language.text("새 문제는 내일 열려요.", "Fresh questions open tomorrow.")
        }
        return language.text("새 문제는 \(day.raw)에 열려요.", "Fresh questions open on \(day.raw).")
    }
}

/// The three segments of 기록 (F18): where you are, what you can do, what you answered.
enum RecordsSegment: String, CaseIterable, Identifiable {
    case progress, skills, answers
    var id: String { rawValue }

    func title(_ language: LearningLanguage) -> String {
        switch self {
        case .progress: language.text("진행", "Progress")
        case .skills: language.text("기술", "Skills")
        case .answers: language.text("답변", "Answers")
        }
    }
}

/// 기록 (D70, F18): one screen with course position and the next action, the skills with
/// their stages and habits, and the full answer ledger, in three segments.
struct LearningProgressView: View {
    @Environment(ProgressionModel.self) private var model
    @Environment(\.learningLanguage) private var language
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    /// Bumped at midnight and on return to the app, when reviews can become due.
    @State private var clock = 0
    @State private var showsAnswers = false
    @State private var segment = RecordsSegment.progress
    /// Opens the step the row shows, so the row and its action never disagree.
    let onNext: (LearnNextStep.Primary) -> Void
    let onBrowseReviews: () -> Void
    var onContinue: () -> Void = {}
    var onOpenReview: () -> Void = {}

    var body: some View {
        let _ = clock
        let path = LearnPath(state: model.state)
        let evidence = LearningEvidence(state: model.state, path: path)
        let primary = model.nextStep(for: path).primary
        let next = NextStepCopy.primary(primary, path: path, state: model.state, language: language)
        ScrollView {
            GTLandingStack {
                Text(language.text("기록", "Records"))
                    .font(GT.title(30)).foregroundStyle(GT.onFelt)
                    .accessibilityAddTraits(.isHeader)
                segmentPicker
                switch segment {
                case .progress:
                    VStack(alignment: .leading, spacing: GT.Space.related) {
                        nextRow(next) { onNext(primary) }
                        position(evidence)
                    }
                    links
                case .skills:
                    RecordsView(onContinue: onContinue, onOpenReview: onOpenReview, embedded: true)
                case .answers:
                    answers(evidence)
                }
            }
            .padding(.bottom, GT.Space.section)
        }
        .gtTabBarClearance()
        .background(FeltBackground())
        .gtChrome(leading: {
            ChromeButton.back(language.text("배우기로", "Back to Learn")) { dismiss() }
                .accessibilityIdentifier("progress-back")
        })
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("progress-page")
        #if DEBUG
        .onAppear {
            let env = ProcessInfo.processInfo.environment
            if let raw = env["GT_DEMO_RECORDS_SEGMENT"], let demo = RecordsSegment(rawValue: raw) { segment = demo }
            if env["GT_DEMO_REPLAY"] != nil || ["records", "activity"].contains(env["GT_DEMO_TAB"]) { segment = .skills }
            if env["GT_DEMO_PROGRESS_ANSWERS"] == "1" {
                segment = .answers
                showsAnswers = true
            }
        }
        #endif
        .onChange(of: scenePhase) { _, phase in if phase == .active { clock &+= 1 } }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            clock &+= 1
        }
    }

    private var segmentPicker: some View {
        let shape = RoundedRectangle(cornerRadius: GT.Radius.control, style: .continuous)
        let layout = textSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 4))
                                                  : AnyLayout(HStackLayout(spacing: 4))
        return layout {
            ForEach(RecordsSegment.allCases) { item in
                let selected = item == segment
                Button { segment = item } label: {
                    Text(item.title(language)).font(GT.semibold(15))
                        .foregroundStyle(selected ? GT.actionInk : GT.onFelt)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(selected ? GT.actionFill : Color.clear, in: shape)
                        .contentShape(shape)
                }
                .buttonStyle(GTPress())
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("records-segment-\(item.rawValue)")
            }
        }
        .padding(4)
        .background(GT.glass, in: RoundedRectangle(cornerRadius: GT.Radius.control + 4, style: .continuous))
    }

    private func nextRow(_ next: NextStepCopy, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(next.title).font(GT.title(20)).foregroundStyle(GT.ink)
                    Text(next.action).font(GT.semibold(14)).foregroundStyle(GT.cta)
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Image(systemName: "chevron.right").foregroundStyle(GT.inkSecondary).accessibilityHidden(true)
            }
            .padding(GT.Space.card)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(GT.glass, in: RoundedRectangle(cornerRadius: GT.Radius.panel, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: GT.Radius.panel).strokeBorder(GT.borderStrong, lineWidth: 1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(GTPress())
        .accessibilityLabel(language.text("다음: \(next.title)", "Next: \(next.title)"))
        .accessibilityHint(next.detail)
        .accessibilityIdentifier("progress-next")
    }

    private func position(_ evidence: LearningEvidence) -> some View {
        let fraction = evidence.lessonCount > 0 ? Double(evidence.lessonsDone) / Double(evidence.lessonCount) : 0
        return VStack(alignment: .leading, spacing: 8) {
            Text(language.text("레슨 \(evidence.lessonCount)개 중 \(evidence.lessonsDone)개 완료",
                               "\(evidence.lessonsDone) of \(evidence.lessonCount) lessons done"))
                .font(GT.semibold(16).monospacedDigit()).foregroundStyle(GT.onFelt)
                .fixedSize(horizontal: false, vertical: true)
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(GT.border)
                    Rectangle().fill(GT.green).frame(width: proxy.size.width * fraction)
                }
            }
            .frame(height: 6)
            .clipShape(Capsule())
            .accessibilityHidden(true)
            Text(language.text("\(evidence.unitNumber)단원 · \(evidence.unit.title(in: language))",
                               "Unit \(evidence.unitNumber) · \(evidence.unit.title(in: language))"))
                .font(GT.body(14)).foregroundStyle(GT.onFeltSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("progress-position")
    }

    private func answers(_ evidence: LearningEvidence) -> some View {
        VStack(alignment: .leading, spacing: GT.Space.related) {
            SectionLabel(text: language.text("답한 기록", "Your answers"), onDark: true)
            if !showsAnswers {
                if evidence.lessonFirstAnswers.total > 0 {
                    ledgerRow(language.text("첫 답 정답 수", "Correct first answers"),
                              value: tally(evidence.lessonFirstAnswers), id: "progress-lesson-first")
                } else {
                    let hasSavedAnswers = evidence.pairLessonAnswersWithHelp > 0
                        || evidence.sameQuestionAgain.total > 0 || evidence.reviewFirstAnswers.total > 0
                    Text(hasSavedAnswers
                         ? language.text("저장한 답은 답변 기록에서 볼 수 있어요.", "Open answer history to see your saved answers.")
                         : language.text("첫 답을 내면 여기에서 볼 수 있어요.", "Your first lesson answer will appear here."))
                        .font(GT.body(15))
                        .foregroundStyle(GT.onFeltSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Button {
                showsAnswers.toggle()
            } label: {
                linkLabel(showsAnswers
                    ? language.text("답변 기록 접기", "Hide answer history")
                    : language.text("답변 기록 보기", "Open answer history"),
                          symbol: showsAnswers ? "chevron.up" : "chevron.down")
            }
            .buttonStyle(GTPress())
            .accessibilityIdentifier("progress-answer-history")
            if showsAnswers {
                ledger(evidence)
                pilot(evidence)
                Text(language.text("칩과 테이블 결과는 여기에 세지 않아요. 정확한 답만 맞은 답으로 세요.",
                                   "Chips and table results are not counted here. Only exact answers count as right."))
                    .font(GT.body(12)).foregroundStyle(GT.onFeltMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func ledger(_ evidence: LearningEvidence) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionLabel(text: language.text("답변 종류별 기록", "Answers by type"), onDark: true)
                .padding(.bottom, 4)
            ledgerRow(language.text("레슨에서 처음 낸 답", "First answers in lessons"),
                      value: tally(evidence.lessonFirstAnswers),
                      note: language.text("처음 보는 문제에 바로 낸 답", "Answers to questions you saw for the first time"),
                      id: "progress-lesson-first")
            ledgerRow(language.text("새 카드로 다시 본 복습", "Review on new cards"),
                      value: tally(evidence.reviewFirstAnswers),
                      note: reviewHistoryNote(evidence),
                      id: "progress-review-first")
            ledgerRow(language.text("틀린 문제 다시 풀기", "Retrying missed questions"),
                      value: tally(evidence.sameQuestionAgain),
                      note: language.text("같은 문제를 고쳐 낸 답", "Answers after fixing the same question"),
                      id: "progress-same-again")
            if model.state.pairLesson != nil {
                ledgerRow(language.text("도움을 본 답 (원 페어 레슨)", "Answers with help (one-pair lesson)"),
                          value: tally(.init(right: evidence.pairLessonAnswersWithHelp, total: evidence.pairSoloAnswers)),
                          note: language.text("맞은 답으로 세지 않아요.", "Not counted as right."),
                          id: "progress-with-help")
            }
        }
    }

    private func reviewHistoryNote(_ evidence: LearningEvidence) -> String {
        if evidence.includesUndatedReviews {
            return language.text("예전에 푼 원 페어 복습도 포함해요.", "Includes one-pair reviews from earlier.")
        }
        if let day = evidence.historySince {
            return language.text("\(day.raw)부터 쌓인 복습 답이에요.", "Review answers since \(day.raw).")
        }
        return language.text("며칠 뒤 다른 카드로 맞힌 답", "Answers a few days later on a different card")
    }

    private func pilot(_ evidence: LearningEvidence) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionLabel(text: language.text("기술별 새 패 복습", "New-hand reviews by skill"), onDark: true)
                .padding(.bottom, 4)
            ForEach(LearningEvidence.PilotSkill.allCases, id: \.self) { skill in
                ledgerRow(name(skill), value: tally(evidence.pilot[skill] ?? .init()),
                          id: "progress-skill-\(skill.rawValue)")
            }
        }
    }

    private var links: some View {
        VStack(alignment: .leading, spacing: 0) {
            NavigationLink(value: LearnRoute.lessonResults) {
                linkLabel(language.text("레슨 결과", "Lesson results"))
            }
            .buttonStyle(GTPress())
            .accessibilityIdentifier("progress-lesson-results")
            linkRow(language.text("복습 둘러보기", "Browse reviews"), id: "progress-course-review", action: onBrowseReviews)
        }
    }

    private func linkRow(_ title: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { linkLabel(title) }
            .buttonStyle(GTPress())
            .accessibilityIdentifier(id)
    }

    private func linkLabel(_ title: String, symbol: String = "chevron.right") -> some View {
        HStack {
            Text(title).font(GT.semibold(15)).foregroundStyle(GT.onFelt)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(GT.onFeltSecondary)
                .accessibilityHidden(true)
        }
        .frame(minHeight: 44)
        .overlay(alignment: .bottom) { Rectangle().fill(GT.border).frame(height: 1) }
        .contentShape(Rectangle())
    }

    private func ledgerRow(_ title: String, value: String, note: String? = nil, id: String) -> some View {
        let name = Text(title).font(GT.body(15)).foregroundStyle(GT.onFelt)
        let count = Text(value).font(GT.semibold(15).monospacedDigit()).foregroundStyle(GT.onFelt)
        return VStack(alignment: .leading, spacing: 2) {
            ViewThatFits(in: .horizontal) {
                if !textSize.isAccessibilitySize {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        name.fixedSize()
                        Spacer(minLength: 8)
                        count.fixedSize()
                    }
                }
                VStack(alignment: .leading, spacing: 2) {
                    name
                    count
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            if let note {
                Text(note).font(GT.body(12)).foregroundStyle(GT.onFeltMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) { Rectangle().fill(GT.border).frame(height: 1) }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(id)
    }

    /// Owner, 2026-12-02: "Not yet" with no answers, "so far" below five, never "0 of 0".
    private func tally(_ t: LearningEvidence.Tally) -> String {
        if t.total == 0 { return language.text("아직 없어요", "Not yet") }
        if t.total < LearningEvidence.sparseBelow {
            return language.text("지금까지 \(t.total)개 중 \(t.right)개", "\(t.right) of \(t.total) so far")
        }
        return language.text("\(t.total)개 중 \(t.right)개", "\(t.right) of \(t.total)")
    }

    private func name(_ skill: LearningEvidence.PilotSkill) -> String {
        switch skill {
        case .handRankings: language.text("족보", "Hand rankings")
        case .callPrice: language.text("콜 가격", "Call price")
        case .position: language.text("포지션과 차례", "Position and turn order")
        }
    }
}

struct LessonResultsView: View {
    @Environment(\.learningLanguage) private var language
    @Environment(\.dismiss) private var dismiss
    @Environment(ProgressionModel.self) private var model
    @State private var selected: LearnSavedResult?
    private let units = [LearnPathUnit.unitA, .unitB] + TableCourseUnit.allCases.map(LearnPathUnit.table)

    var body: some View {
        let groups = units.compactMap { unit -> (unit: LearnPathUnit, results: [LearnSavedResult])? in
            let results = unit.savedResults(in: model.state, includeStandalonePair: true)
            return results.isEmpty ? nil : (unit, results)
        }
        ScrollView {
            VStack(alignment: .leading, spacing: GT.Space.section) {
                Text(language.text("레슨 결과", "Lesson results"))
                    .font(GT.title(30)).foregroundStyle(GT.onFelt)
                    .accessibilityAddTraits(.isHeader)
                if groups.isEmpty {
                    Text(language.text("레슨을 마치면 여기에 결과가 보여요.", "Finish a lesson to see your score here."))
                        .font(GT.body(16)).foregroundStyle(GT.onFeltSecondary)
                }
                ForEach(groups, id: \.unit) { group in
                    VStack(alignment: .leading, spacing: GT.Space.related) {
                        SectionLabel(text: group.unit.title(in: language), onDark: true)
                        ForEach(group.results) { card in
                            Button { selected = card } label: {
                                HStack {
                                    Text(card.lesson.title(in: language)).font(GT.semibold(16))
                                        .fixedSize(horizontal: false, vertical: true)
                                    Spacer(minLength: GT.Space.compact)
                                    Image(systemName: "chevron.right").accessibilityHidden(true)
                                }
                                .foregroundStyle(GT.onFelt).frame(minHeight: 44).contentShape(Rectangle())
                            }
                            .buttonStyle(GTPress())
                            .accessibilityIdentifier("lesson-results-\(card.id)")
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(GT.Space.edge)
        }
        .gtTabBarClearance()
        .background(FeltBackground())
        .gtChrome(leading: {
            ChromeButton.back(language.text("기록으로", "Back to Records")) { dismiss() }
                .accessibilityIdentifier("lesson-results-back")
        })
        .sheet(item: $selected) { card in
            LearnLessonResult(lesson: card.lesson, result: card.score)
        }
    }
}
