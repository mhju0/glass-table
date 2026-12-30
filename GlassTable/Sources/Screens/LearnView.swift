import SwiftUI
import UIKit
import GlassTableDrills

/// Learn leads with one guided path (owner, 2026-11-29, swipe deck E3 + E4): the current
/// unit's lessons as a deck that opens on the current lesson, the unit as a fanned hand
/// that opens the whole course, then the optional practice below.
struct LearnView: View {
    @Environment(ProgressionModel.self) private var model
    @Environment(\.learningLanguage) private var language
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.scenePhase) private var scenePhase
    let onOpenNode: (CurriculumNode) -> Void
    /// A finished lesson's replay: fresh questions on that lesson or its unit.
    let onOpenCourseReview: (CourseReviewScope?) -> Void
    let onStartNewReview: (CourseReviewScope) -> Void
    /// Five questions on one skill, the round the practice screen runs.
    let onOpenPractice: (Concept) -> Void
    /// The practice screen's skill picker, the way on once every lesson is passed (D38).
    let onChoosePractice: () -> Void
    let onOpenBasics: () -> Void
    let onOpenUnitA: () -> Void
    let onOpenUnitB: () -> Void
    let onOpenTableCourse: (TableCourseUnit) -> Void
    let onOpenPairLesson: () -> Void
    let onOpenPairFollowUp: (PairLessonFollowUpKind) -> Void
    let onOpenGuidedHand: () -> Void
    var onResumeOpening: () -> Void = {}
    /// The older skill review (five due skills).
    var onOpenSkillReview: () -> Void = {}
    /// Switches to Play, the next step once the course is done.
    var onOpenPlay: () -> Void = {}
    /// Pops the pushed Progress pages back to Learn.
    var onReturnToLearn: () -> Void = {}
    /// A lesson opened ahead of the suggested order, awaiting the learner's choice.
    @State private var early: CurriculumNode?
    @State private var pairReviewDay: DayKey?
    @State private var courseReviewDay: DayKey?
    @State private var showsCourse = false
    @State private var showsElectives = false
    /// A lesson picked in the course sheet opens once the sheet has gone.
    @State private var pendingCourseCard: LearnPathCard?
    @State private var pendingResultUnit: LearnPathUnit?
    @State private var completedLesson: LearnPathCard?

    private var marked: MarkedLesson? { model.markedLesson }
    private var stacks: Bool { dynamicTypeSize.isAccessibilitySize }
    private var path: LearnPath { LearnPath(state: model.state) }
    private static let basicsRowID = "learn-basics-row"

    var body: some View {
        let path = path
        let next = model.nextStep(for: path)
        let card = path.currentUnit.cards[path.deckStartIndex]
        let resumesCurrentLesson = card.opens && next.primary == .resumeLesson(card.lesson)
        ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text(language.text("배우기", "Learn")).font(GT.title(30))
                        .foregroundStyle(GT.onFelt)
                        .accessibilityAddTraits(.isHeader)
                    unitLine(path)
                        .padding(.bottom, GT.Space.related)
                    if next.primary != .lesson && !resumesCurrentLesson {
                        let copy = NextStepCopy.primary(next.primary, path: path, state: model.state, language: language)
                        recommendation(title: copy.title, detail: copy.detail,
                                       status: language.text("다음", "Next"), action: copy.action,
                                       id: copy.id, emphasized: true) { perform(next.primary) }
                    }
                    // Once the whole path is done, one line says so.
                    if coreComplete && !path.isComplete { coreCompleteLine }
                    if path.isComplete {
                        Label(language.text("추천 과정 완료", "Recommended course complete"), systemImage: "checkmark.circle.fill")
                            .font(GT.semibold(16))
                            .foregroundStyle(GT.onFelt)
                            .padding(.vertical, GT.Space.compact)
                            .accessibilityIdentifier("learn-journey-complete")
                    }
                    if card.opens {
                        CurrentLessonCard(card: card, count: path.currentUnit.cards.count,
                                          leadsNextAction: next.primary == .lesson || resumesCurrentLesson) {
                            open(card)
                        }
                    }
                    todayItems(next)
                    entrances.padding(.top, GT.Space.section)
                }
                .padding(GT.Space.edge)
                .gtTabBarClearance()
        }
        .background(FeltBackground())
        .navigationDestination(for: LearnRoute.self) { page(for: $0).modifier(ProgressSaveNotice()) }
        .onAppear {
            refreshPairReviewDay()
            #if DEBUG
            let demo = ProcessInfo.processInfo.environment
            if demo["GT_DEMO_COURSE_SHEET"] != nil { showsCourse = true }
            #endif
        }
        .sheet(isPresented: $showsCourse, onDismiss: openPendingCourseChoice) {
            CourseSheet(path: path, onOpen: { card in
                pendingCourseCard = card
                showsCourse = false
            }, onOpenResults: { unit in
                pendingResultUnit = unit
                showsCourse = false
            })
        }
        .sheet(item: $completedLesson) { card in
            if case .lessonResult(let result) = card.destination {
                LearnLessonResult(lesson: card.lesson, result: result)
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { refreshPairReviewDay() }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            refreshPairReviewDay()
        }
    }

    // MARK: Top

    /// Three named doors under the next step (D70, F04): the course, the records, and
    /// everything optional. Every older entry point lives behind one of them.
    private var entrances: some View {
        let layout = stacks ? AnyLayout(VStackLayout(alignment: .leading, spacing: GT.Space.compact))
                            : AnyLayout(HStackLayout(alignment: .top, spacing: GT.Space.compact))
        return layout {
            Button { showsCourse = true } label: {
                entranceLabel(language.text("전체 과정", "Course"), symbol: "square.grid.2x2")
            }
            .buttonStyle(GTPress())
            .accessibilityIdentifier("learn-view-course")
            NavigationLink(value: LearnRoute.progress) {
                entranceLabel(language.text("기록", "Records"), symbol: "chart.bar.doc.horizontal")
            }
            .buttonStyle(GTPress())
            .accessibilityIdentifier("learn-progress")
            NavigationLink(value: LearnRoute.study) {
                entranceLabel(language.text("선택 공부", "Extra study"), symbol: "books.vertical")
            }
            .buttonStyle(GTPress())
            .accessibilityIdentifier("learn-study")
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func entranceLabel(_ title: String, symbol: String) -> some View {
        let shape = RoundedRectangle(cornerRadius: GT.Radius.control, style: .continuous)
        return VStack(spacing: 4) {
            // Symbols differ in height; one frame keeps the three titles on a line.
            Image(systemName: symbol).font(.system(size: 18, weight: .semibold))
                .frame(height: 24).accessibilityHidden(true)
            Text(title).font(GT.semibold(15)).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(GT.onFelt)
        .padding(.vertical, GT.Space.related).padding(.horizontal, GT.Space.compact)
        .frame(maxWidth: .infinity, minHeight: 64, maxHeight: .infinity)
        .background(GT.glass, in: shape)
        .overlay(shape.strokeBorder(GT.border, lineWidth: 1))
        .contentShape(shape)
    }

    /// Today holds two rows at most: once Today's hand shows, one review fits beside it.
    private func todayLimit(_ next: LearnNextStep) -> Int {
        min(showsDailyHand ? 1 : 2, next.secondary.count)
    }

    /// Today's hand is a call-or-fold decision, so it waits until a lesson has asked one.
    private var showsDailyHand: Bool {
        #if DEBUG
        if ProcessInfo.processInfo.environment["GT_DEMO_DAILY_UNLOCKED"] != nil { return true }
        #endif
        return model.record(for: .callFold).total > 0
            || model.state.progress(in: .priceChance)?.hasSeenCallFoldQuestion == true
    }

    /// Today's hand, then the short review that can wait on the learner, at most two rows.
    /// Anything beyond that sits on the study page, so no destination is removed.
    @ViewBuilder private func todayItems(_ next: LearnNextStep) -> some View {
        let limit = todayLimit(next)
        VStack(alignment: .leading, spacing: GT.Space.compact) {
            if showsDailyHand { dailyHandRow }
            ForEach(Array(next.secondary.prefix(limit).enumerated()), id: \.offset) { _, item in
                secondaryButton(item)
            }
        }
        .padding(.top, GT.Space.related)
    }

    private var dailyHandRow: some View {
        let day = courseReviewDay ?? model.courseReviewDay
        let solved = model.hasSolvedDailyHand(on: day)
        let shape = RoundedRectangle(cornerRadius: GT.Radius.control, style: .continuous)
        let title = solved ? language.text("오늘의 한 판 완료 · 다시 보기", "Today's hand done · See it again")
                           : language.text("오늘의 한 판", "Today's hand")
        return NavigationLink(value: LearnRoute.daily(day)) {
            HStack(spacing: GT.Space.related) {
                Image(systemName: solved ? "checkmark.circle.fill" : "suit.spade.fill").accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(GT.semibold(15)).fixedSize(horizontal: false, vertical: true)
                    if !solved {
                        Text(language.text("1분이면 끝나요", "Takes about a minute"))
                            .font(GT.body(13)).foregroundStyle(GT.onFeltSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: GT.Space.compact)
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(GT.onFeltSecondary).accessibilityHidden(true)
            }
            .foregroundStyle(GT.onFelt)
            .padding(.horizontal, GT.Space.related).padding(.vertical, GT.Space.compact)
            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            .background(GT.glass, in: shape)
            .overlay(shape.strokeBorder(GT.border, lineWidth: 1))
            .contentShape(shape)
        }
        .buttonStyle(GTPress())
        .accessibilityIdentifier(solved ? "learn-daily-hand-done" : "learn-daily-hand")
    }

    private func secondaryButton(_ item: LearnNextStep.Secondary) -> some View {
        let copy = NextStepCopy.secondary(item, language: language)
        let shape = RoundedRectangle(cornerRadius: GT.Radius.control, style: .continuous)
        return Button {
            switch item {
            case .reviewResults(let scope): onOpenCourseReview(scope)
            case .skillReview, .skillReviewResults: onOpenSkillReview()
            case .missedTopics: onStartNewReview(.journeyPractice)
            }
        } label: {
            HStack(spacing: GT.Space.related) {
                Image(systemName: "arrow.counterclockwise").accessibilityHidden(true)
                Text(copy.title).font(GT.semibold(15)).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: GT.Space.compact)
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(GT.onFeltSecondary).accessibilityHidden(true)
            }
            .foregroundStyle(GT.onFelt)
            .padding(.horizontal, GT.Space.related).padding(.vertical, GT.Space.compact)
            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            .background(GT.glass, in: shape)
            .overlay(shape.strokeBorder(GT.border, lineWidth: 1))
            .contentShape(shape)
        }
        .buttonStyle(GTPress())
        .accessibilityIdentifier(copy.id)
    }

    @ViewBuilder private func page(for route: LearnRoute) -> some View {
        switch route {
        case .progress:
            LearningProgressView(onNext: { primary in
                onReturnToLearn()
                perform(primary)
            }, onBrowseReviews: { onOpenCourseReview(nil) },
               onContinue: onReturnToLearn, onOpenReview: onOpenSkillReview)
        case .lessonResults:
            LessonResultsView()
        case .study:
            studyPage
        case .daily(let day):
            DailyHandView(day: day,
                          solvedAtOpen: model.hasSolvedDailyHand(on: day),
                          onClose: onReturnToLearn)
        }
    }

    /// 선택 공부: the optional reviews, electives and the older practice, all still here.
    private var studyPage: some View {
        let path = path
        let next = model.nextStep(for: path)
        let resumesMilestone: Bool = if case .resumeLesson(.table(let lesson)) = next.primary {
            lesson.unit == .milestone
        } else {
            false
        }
        return ScrollViewReader { scrollProxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text(language.text("선택 공부", "Extra study")).font(GT.title(30))
                        .foregroundStyle(GT.onFelt)
                        .accessibilityAddTraits(.isHeader)
                        .padding(.bottom, GT.Space.related)
                    ForEach(Array(next.secondary.dropFirst(todayLimit(next)).enumerated()), id: \.offset) { _, item in
                        secondaryButton(item)
                    }
                    freshUpcoming(next)
                    pairFollowUps
                    Button { onOpenCourseReview(nil) } label: {
                        HStack {
                            Text(language.text("복습 둘러보기", "Browse reviews")).font(GT.semibold(15)).foregroundStyle(GT.onFelt)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 8)
                            Image(systemName: "chevron.right").foregroundStyle(GT.onFeltSecondary).accessibilityHidden(true)
                        }
                        .frame(minHeight: 48)
                        .overlay(alignment: .bottom) { Rectangle().fill(GT.border).frame(height: 1) }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(GTPress())
                    .accessibilityIdentifier("learn-browse-reviews")
                    if !resumesMilestone, model.state.availableOptionalTableUnits.contains(.milestone) {
                        tableCourseRow(.milestone)
                    }
                    electives
                    sectionHeader(language.text("기술 연습", "Skill practice"), count: nil)
                    recommendationForMarkedLesson
                    if marked == nil { allDoneLine }
                    // A lesson kept from an older path has no track row.
                    if case .inProgress(let node)? = marked, Curriculum.track(containing: node) == nil {
                        lessonRow(node)
                    }
                    ForEach(Curriculum.tracks.filter { !$0.isOptional }) { trackSection($0) }
                    if marked != .basics { basicsRow }
                    guidedHandRow
                }
                .padding(GT.Space.edge)
                .gtTabBarClearance()
            }
            #if DEBUG
            .task {
                guard ProcessInfo.processInfo.environment["GT_DEMO_LEARN_ELECTIVES"] == "1" else { return }
                showsElectives = true
                await Task.yield()
                scrollProxy.scrollTo("learn-elective-lessons", anchor: .top)
            }
            #endif
        }
        .background(FeltBackground())
        .gtChrome(leading: {
            ChromeButton.back(language.text("배우기로", "Back to Learn")) { onReturnToLearn() }
                .accessibilityIdentifier("study-back")
        })
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("study-page")
    }

    @ViewBuilder private func freshUpcoming(_ next: LearnNextStep) -> some View {
        if let day = next.freshQuestionsOpen {
            Label(NextStepCopy.opens(day, today: courseReviewDay ?? model.courseReviewDay, language: language),
                  systemImage: "calendar")
                .font(GT.body(14))
                .foregroundStyle(GT.onFeltSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, GT.Space.compact)
                .accessibilityIdentifier("learn-fresh-upcoming")
        }
    }

    /// "♠ Unit 1 · Follow a hand" with the unit's done count on the right.
    private func unitLine(_ path: LearnPath) -> some View {
        let row = path.currentUnit
        let text = Label {
            Text(stacks ? row.unit.title(in: language)
                        : LearnPathCopy.keepingLastWords(LearnPathCopy.unitLine(row, language), dynamicTypeSize))
                .font(GT.semibold(15)).foregroundStyle(GT.onFeltSecondary)
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: LearnPathCopy.suitSymbol(unit: row.number))
                .foregroundStyle(LearnPathCopy.suitInk(unit: row.number))
        }
        let completion = language.text("\(row.cards.count)개 중 \(row.scoredCount)개 완료",
                                       "\(row.scoredCount) of \(row.cards.count) lessons done")
        let shortCompletion = language.text("\(row.cards.count)개 중 \(row.scoredCount)개 완료",
                                            "\(row.scoredCount) of \(row.cards.count) done")
        let count = Text(verbatim: shortCompletion)
            .font(GT.semibold(15).monospacedDigit()).foregroundStyle(GT.onFelt)
            .fixedSize(horizontal: false, vertical: true)
        // The spacer is the whole gap: a long English unit name needs the rest of the row.
        return layoutStack(spacing: stacks ? 4 : 0) {
            text
            if !stacks { Spacer(minLength: GT.Space.compact) }
            count
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(LearnPathCopy.unitLine(row, language))
        .accessibilityValue(completion)
        .accessibilityIdentifier("learn-unit-line")
    }

    private func open(_ card: LearnPathCard) {
        switch card.destination {
        case .unit(let unit): openUnit(unit)
        case .review(let scope): onOpenCourseReview(scope)
        case .lessonResult: completedLesson = card
        case nil: break
        }
    }

    /// A lesson or result picked in the course sheet opens once the sheet has gone.
    private func openPendingCourseChoice() {
        if let card = pendingCourseCard {
            pendingCourseCard = nil
            if case .lessonResult = card.destination {} else { onReturnToLearn() }
            open(card)
        } else if let unit = pendingResultUnit {
            pendingResultUnit = nil
            openUnit(unit)
        }
    }

    /// Opens exactly what the next step names.
    private func perform(_ primary: LearnNextStep.Primary) {
        switch primary {
        case .resumeOpening: onResumeOpening()
        case .resumeCourseReview(let scope): onOpenCourseReview(scope)
        case .resumeSkillReview: onOpenSkillReview()
        case .resumePairLesson: onOpenPairLesson()
        case .resumeLesson(let lesson): openUnit(lesson.unit)
        case .resumePairFollowUp(let kind), .pairFollowUp(let kind): onOpenPairFollowUp(kind)
        case .freshQuestions: onStartNewReview(.spacedMastery)
        case .lesson:
            let path = path
            if let card = path.currentUnit.cards.first(where: { $0.status == .current || $0.status == .started }) {
                open(card)
            }
        case .courseComplete: onOpenPlay()
        }
    }

    private func openUnit(_ unit: LearnPathUnit) {
        switch unit {
        case .unitA: onOpenUnitA()
        case .unitB: onOpenUnitB()
        case .table(let unit): onOpenTableCourse(unit)
        }
    }

    private var coreComplete: Bool {
        model.state.coreCourseFinished
    }

    private var coreCompleteLine: some View {
        Label(language.text("기본 과정 완료", "Core lessons complete"), systemImage: "checkmark.circle.fill")
            .font(GT.semibold(16))
            .foregroundStyle(GT.onFelt)
            .padding(.vertical, GT.Space.compact)
            .accessibilityIdentifier("learn-course-complete")
    }

    @ViewBuilder private var electives: some View {
        Button {
            showsElectives.toggle()
        } label: {
            HStack(spacing: GT.Space.related) {
                Text(showsElectives ? language.text("선택 레슨 접기", "Hide optional lessons")
                                    : language.text("선택 레슨 보기", "Browse optional lessons"))
                    .font(GT.semibold(16))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: GT.Space.compact)
                Image(systemName: showsElectives ? "chevron.up" : "chevron.down")
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(GTPress())
        .foregroundStyle(GT.onFelt)
        .accessibilityIdentifier("learn-elective-lessons")
        .id("learn-elective-lessons")
        .padding(.top, GT.Space.section)
        if showsElectives {
            ForEach(model.state.availableOptionalTableUnits.filter { $0 != .milestone }) { unit in
                tableCourseRow(unit)
            }
            ForEach(Curriculum.tracks.filter(\.isOptional)) { trackSection($0) }
        }
    }

    /// An optional unit outside the path: the practice hand and the electives.
    private func tableCourseRow(_ unit: TableCourseUnit) -> some View {
        let progress = model.state.progress(in: unit)
        let label = unit.title(in: language)
        let detail: String
        let action: String
        if progress?.phase == .finished {
            detail = language.text("레슨 완료", "Lessons complete")
            action = language.text("결과 보기", "View results")
        } else {
            detail = (progress?.lesson ?? unit.lessons[0]).title(in: language)
            action = progress != nil ? language.text("이어서", "Continue") : language.text("열기", "Open")
        }
        return recommendation(title: label, detail: detail, status: nil, action: action,
                              id: "learn-table-\(unit.rawValue)", emphasized: false) {
            onOpenTableCourse(unit)
        }
    }

    /// The older practice path keeps its own marked lesson, below the deck.
    @ViewBuilder private var recommendationForMarkedLesson: some View {
        switch marked {
        case .basics:
            // The deck leads, so the basics are an option here, not a second start.
            recommendation(title: basicsTitle, detail: basicsDetail,
                           status: nil, action: language.text("열기", "Open"),
                           id: "learn-basics-start", emphasized: false, perform: onOpenBasics)
        case .inProgress(let node), .next(let node):
            if let mark = mark(for: node) {
                let challenge = Curriculum.track(containing: node)?.challenge?.baseID == node.baseID
                recommendation(title: learningNodeTitle(node, language: language, asChallenge: challenge),
                               detail: learningNodeDescription(node, language: language, asChallenge: challenge),
                               status: mark.tag(language, step: node.level), action: mark.action(language),
                               id: mark.actionID, emphasized: false) { open(node) }
            }
        case nil:
            EmptyView()
        }
    }

    private func recommendation(title: String, detail: String, status: String?, action: String,
                                id: String, emphasized: Bool, perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            VStack(alignment: .leading, spacing: GT.Space.compact) {
                if let status {
                    Text(status).font(GT.semibold(12))
                        .foregroundStyle(emphasized ? GT.tableAccent : GT.inkSecondary)
                }
                Text(title).font(GT.title(22))
                    .foregroundStyle(emphasized ? GT.onTable : GT.ink)
                Text(detail).font(GT.body(14))
                    .foregroundStyle(emphasized ? GT.onTableSecondary : GT.inkSecondary)
                    .lineSpacing(GT.Typography.bodyLineSpacing)
                pill(action, filled: emphasized)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(GT.Space.card)
            .background(emphasized ? GT.tableFelt : GT.glass,
                        in: RoundedRectangle(cornerRadius: GT.Radius.panel, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(GTPress())
        .accessibilityLabel("\(action), \(title)")
        .accessibilityHint(detail)
        .accessibilityIdentifier(id)
        .padding(.bottom, GT.Space.compact)
    }

    @ViewBuilder private var pairFollowUps: some View {
        if let followUp = model.state.pairLessonFollowUp {
            let today = pairReviewDay ?? PairLessonFollowUpProgress.localDay(at: model.pairLessonNow)
            if today < followUp.reviewDueDay, followUp.attempt(for: .review)?.finished == false {
                Label(language.text("원 페어 복습은 레슨 다음 날 열려요.",
                                    "One-pair review opens the day after the lesson."),
                      systemImage: "calendar")
                    .font(GT.body(14))
                    .foregroundStyle(GT.onFeltSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, GT.Space.compact)
                    .accessibilityIdentifier("learn-pair-review-upcoming")
            }
        }
    }

    private func refreshPairReviewDay() {
        pairReviewDay = PairLessonFollowUpProgress.localDay(at: model.pairLessonNow)
        courseReviewDay = model.courseReviewDay
    }

    /// Nothing left to mark: say so, and still lead somewhere (D38).
    private var allDoneLine: some View {
        Button(action: onChoosePractice) {
            layoutStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(language.text("연습 레슨을 마쳤어요", "Practice lessons complete"))
                        .font(GT.semibold(15)).foregroundStyle(GT.onFelt)
                    Text(language.text("궁금한 주제를 다시 연습하거나 복습할 때 돌아오세요.",
                                       "Practice any topic again, or return for a review."))
                        .font(GT.body(13)).foregroundStyle(GT.onFeltSecondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                if !stacks { Spacer(minLength: 8) }
                // The next-step card holds the one amber action.
                pill(language.text("연습", "Practice"), filled: false)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 8)
            .overlay(alignment: .bottom) { Rectangle().fill(GT.border).frame(height: 1) }
            .contentShape(Rectangle())
        }
        .buttonStyle(GTPress())
        .accessibilityIdentifier("learn-all-done")
    }

    // MARK: Tracks

    private func trackSection(_ track: LearningTrack) -> some View {
        // Each lesson counts once per step (D53); a track without steps counts lessons.
        let steps = track.lessons.flatMap(Curriculum.lessonSteps(for:))
        let cleared = steps.filter { model.state.nodes[$0.id]?.cleared == true }.count
        return VStack(alignment: .leading, spacing: 0) {
            sectionHeader(track.id.title(in: language), count: (cleared, steps.count),
                          countsSteps: steps.count > track.lessons.count)
            ForEach(track.lessons, id: \.id) { lesson in
                lessonRow(lesson)
                if track.id == .basics, Curriculum.taughtConcept(of: lesson) == .showdown {
                    pairLessonRow
                }
            }
            if let challenge = track.challenge { challengeLine(challenge) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("track-\(track.id.rawValue)")
    }

    private func sectionHeader(_ title: String, count: (passed: Int, of: Int)?,
                               countsSteps: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(GT.title(17)).foregroundStyle(GT.onFelt)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            if let count {
                Text("\(count.passed)/\(count.of)")
                    .font(GT.semibold(13).monospacedDigit()).foregroundStyle(GT.onFeltSecondary)
                    .accessibilityLabel(countsSteps
                        ? language.text("\(count.of)단계 중 \(count.passed)단계 통과",
                                        "\(count.passed) of \(count.of) steps passed")
                        : language.text("\(count.of)개 중 \(count.passed)개 통과",
                                        "\(count.passed) of \(count.of) passed"))
            }
        }
        .padding(.top, 22).padding(.bottom, 4)
    }

    private var pairLessonRow: some View {
        let progress = model.state.pairLesson
        let score = progress?.bestFirstRight.map {
            language.text("혼자 풀기 최고 \($0)/8", "Best solo score \($0)/8")
        }
        return row(id: "pair-lesson", title: language.text("원 페어 비교하기", "Compare one-pair hands"),
                   detail: language.text("카드를 바꿔 가며 더 높은 페어를 찾아요",
                                         "Find the higher pair on different deals"),
                   passed: (progress?.bestFirstRight ?? 0) >= PassMark.required(questions: 8),
                   best: score, mark: progress.map { $0.phase != .finished } == true ? .inProgress : nil,
                   practice: nil, open: onOpenPairLesson, buttonID: "learn-pair-lesson") {
            SkillGlyph(concept: .showdown)
        }
    }

    private func lessonRow(_ node: CurriculumNode) -> some View {
        let concept = Curriculum.taughtConcept(of: node)
        let title = concept.map { skillNames($0, language: language).lead }
            ?? learningNodeTitle(node, language: language)
        let detail = concept.map { conceptBlurb($0, language: language) }
            ?? learningNodeDescription(node, language: language)
        let steps = Curriculum.lessonSteps(for: node)
        let passedSteps = steps.filter { model.state.nodes[$0.id]?.cleared == true }.count
        let target = rowTarget(node, steps: steps)
        let lesson = row(id: node.id, title: title, term: concept?.term(in: language), detail: detail,
                         passed: model.state.nodes[node.id]?.cleared == true,
                         best: bestLine(target), mark: mark(for: target), markedStep: target.level,
                         steps: steps.count > 1 ? (passedSteps, steps.count) : nil, practice: concept,
                         open: { open(target) }, buttonID: "lesson-\(node.id)") {
            if let concept { SkillGlyph(concept: concept) } else { tile("crown.fill") }
        }
        return asksFirst(target, on: lesson)
    }

    /// The step a lesson's row opens: the marked one, else the first not passed, else
    /// the first step, to play again.
    private func rowTarget(_ node: CurriculumNode, steps: [CurriculumNode]) -> CurriculumNode {
        switch marked {
        case .inProgress(let open)? where open.baseID == node.id && open.kind == node.kind: return open
        case .next(let next)? where next.baseID == node.id && next.kind == node.kind: return next
        default: break
        }
        return steps.first { model.state.nodes[$0.id]?.cleared != true } ?? node
    }

    /// A challenge is optional, so it stays one quiet line unless it is the open lesson.
    @ViewBuilder private func challengeLine(_ challenge: CurriculumNode) -> some View {
        // Once passed, a challenge with a third step offers that step (D53).
        let sharp = Curriculum.stepNode(challenge, at: .sharp)
        let node = sharp.flatMap { step in
            model.state.nodes[challenge.id]?.cleared == true || mark(for: step) != nil ? step : nil
        } ?? challenge
        let title = learningNodeTitle(node, language: language, asChallenge: true)
        if let mark = mark(for: node) {
            row(id: challenge.id, title: title,
                detail: learningNodeDescription(node, language: language, asChallenge: true),
                passed: false, best: bestLine(node), mark: mark, markedStep: node.level,
                practice: nil, open: { open(node) },
                buttonID: "lesson-\(challenge.id)") {
                tile("crown.fill")
            }
        } else {
            let passed = model.state.nodes[node.id]?.cleared == true
            let optional = node.level > .learn
                ? language.text("선택 도전 · \(node.level.rawValue)단계", "Optional challenge · Step \(node.level.rawValue)")
                : language.text("선택 도전", "Optional challenge")
            let best = bestLine(node)
            let line = Button { open(node) } label: {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Image(systemName: passed ? "checkmark" : "crown.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(passed ? GT.green : GT.onFeltSecondary)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(title) · \(optional)").font(GT.semibold(13)).foregroundStyle(GT.onFeltSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                        if let best {
                            Text(best).font(GT.semibold(12)).foregroundStyle(GT.onFeltSecondary)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(GTPress())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel([title, optional, passed ? language.text("통과", "Passed") : nil, best]
                .compactMap { $0 }.joined(separator: ", "))
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("lesson-\(challenge.id)")
            .id(challenge.id)
            asksFirst(node, on: line)
        }
    }

    // MARK: More to try

    private var basicsTitle: String { language.text("홀덤 기초", "Hold'em basics") }
    private var basicsDetail: String { language.text("족보와 확인 문제", "Hand ranks and a quick check") }

    /// Ungraded and outside the tracks. The active recommendation shows it at the top.
    private var basicsRow: some View {
        row(id: Self.basicsRowID, title: basicsTitle, detail: basicsDetail,
                   passed: model.state.basicsLessonCompleted == true, best: nil,
                   mark: nil, practice: nil, open: onOpenBasics,
                   buttonID: "path-basics") {
            tile("suit.spade.fill")
        }
    }

    private var guidedHandRow: some View {
        row(id: "learn-guided-hand-row", title: language.text("함께 한 판", "A hand together"),
            detail: language.text("블라인드부터 카드 공개까지 따라가요", "Follow a hand from blinds to showdown"),
            passed: false, best: nil, mark: nil, practice: nil, open: onOpenGuidedHand,
            buttonID: "learn-guided-hand") {
            tile("hand.draw")
        }
    }

    // MARK: Rows

    private enum RowMark {
        case inProgress, next

        /// The step joins the tag above the first step: "다음 · 2단계" (D53).
        func tag(_ language: LearningLanguage, step: DrillLevel = .learn) -> String {
            let tag = switch self {
            case .inProgress: language.text("진행 중", "In progress")
            case .next: language.text("다음", "Next")
            }
            guard step > .learn else { return tag }
            return tag + language.text(" · \(step.rawValue)단계", " · Step \(step.rawValue)")
        }

        func action(_ language: LearningLanguage) -> String {
            self == .inProgress ? language.text("이어서", "Continue") : language.text("시작", "Start")
        }

        var actionID: String { self == .inProgress ? "learn-continue" : "learn-start" }
    }

    private func mark(for node: CurriculumNode) -> RowMark? {
        switch marked {
        case .inProgress(let open)? where open == node: .inProgress
        case .next(let next)? where next == node: .next
        default: nil
        }
    }

    /// D47: tried but under the pass mark, with the best run so far.
    private func bestLine(_ node: CurriculumNode) -> String? {
        guard model.state.nodes[node.id]?.cleared != true else { return nil }
        return model.state.nodes[node.id]?.best.map {
            language.text("통과 전 · 최고 \($0.right)/\($0.questions)",
                          "Not passed · best \($0.right)/\($0.questions)")
        }
    }

    /// Diagram, title, description and status; then the row's one action. At the
    /// accessibility sizes everything stacks and the action spans the row.
    private func row<Glyph: View>(id: String, title: String, term: String? = nil, detail: String, passed: Bool,
                                  best: String?, mark: RowMark?, markedStep: DrillLevel = .learn,
                                  steps: (passed: Int, of: Int)? = nil, practice: Concept?,
                                  open: @escaping () -> Void, buttonID: String,
                                  @ViewBuilder glyph: () -> Glyph) -> some View {
        let round = practice.flatMap { concept in
            model.state.activeRound.map { $0.concept == concept.rawValue && $0.phase != .finished }
        } ?? false
        let practiceTitle = round ? language.text("연습 이어서", "Continue practice") : language.text("연습", "Practice")
        let showsPractice = mark == nil && practice != nil && (passed || round)
        let status = [mark?.tag(language, step: markedStep), best].compactMap { $0 }
        let stepsLabel = steps.map {
            language.text("\($0.of)단계 중 \($0.passed)단계 통과", "\($0.passed) of \($0.of) steps passed")
        }
        let label = [title, term, detail, passed ? language.text("통과", "Passed") : nil, stepsLabel].compactMap { $0 }
            + status
        let glyphView = glyph()
            .overlay(alignment: .topTrailing) {
                if passed {
                    Circle().fill(GT.green).frame(width: 18, height: 18)
                        .overlay(Image(systemName: "checkmark").font(.system(size: 9, weight: .bold))
                            .foregroundStyle(GT.surface))
                        .offset(x: 5, y: -5)
                        .accessibilityHidden(true)
                }
            }
        let text = VStack(alignment: .leading, spacing: 2) {
            Text(title).font(GT.title(15)).foregroundStyle(GT.onFelt)
                .fixedSize(horizontal: false, vertical: true)
            if let term { Text(term).font(GT.semibold(12)).foregroundStyle(GT.mint) }
            Text(detail).font(GT.body(13)).foregroundStyle(GT.onFeltSecondary)
                .lineSpacing(GT.Typography.bodyLineSpacing)
                .fixedSize(horizontal: false, vertical: true)
            if let steps { stepPips(steps) }
            if let mark {
                Text(mark.tag(language, step: markedStep)).font(GT.semibold(12)).foregroundStyle(GT.onFeltSecondary)
            }
            if let best {
                Text(best).font(GT.semibold(12)).foregroundStyle(GT.onFeltSecondary)
            }
        }
        let main = Button(action: open) {
            layoutStack(spacing: stacks ? 8 : 12) {
                glyphView
                text
                if !stacks, !showsPractice {
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(GT.onFeltSecondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(GTPress())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label.joined(separator: ", "))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier(buttonID)

        let layout = stacks || round ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
                                     : AnyLayout(HStackLayout(alignment: .center, spacing: 10))
        return layout {
            main
            if showsPractice, let practice {
                Button { onOpenPractice(practice) } label: { pill(practiceTitle, filled: false) }
                    .buttonStyle(GTPress())
                    .accessibilityLabel("\(practiceTitle), \(title)")
                    .accessibilityIdentifier("practice-\(practice.rawValue)")
            }
        }
        .padding(.vertical, 10)
        .overlay(alignment: .bottom) {
            Rectangle().fill(GT.border).frame(height: 1).padding(.leading, stacks ? 0 : 76)
        }
        .accessibilityElement(children: .contain)
        .id(id)
    }

    /// One dot per step, filled once passed (D53). Read out in the row's label.
    private func stepPips(_ steps: (passed: Int, of: Int)) -> some View {
        HStack(spacing: 4) {
            ForEach(0..<steps.of, id: \.self) { step in
                Circle()
                    .fill(step < steps.passed ? GT.green : Color.clear)
                    .overlay(Circle().strokeBorder(step < steps.passed ? GT.green : GT.onFeltSecondary,
                                                   lineWidth: 1))
                    .frame(width: 7, height: 7)
            }
        }
        .padding(.top, 3)
        .accessibilityHidden(true)
    }

    /// A stack across the row, or down it at the accessibility sizes.
    private func layoutStack<Content: View>(spacing: CGFloat, @ViewBuilder _ content: () -> Content) -> some View {
        let layout = stacks ? AnyLayout(VStackLayout(alignment: .leading, spacing: spacing))
                            : AnyLayout(HStackLayout(alignment: .center, spacing: spacing))
        return layout(content)
    }

    /// A filled action marks the recommendation; secondary actions use an outline.
    private func pill(_ title: String, filled: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: GT.Radius.control, style: .continuous)
        return Text(title).font(GT.semibold(14))
            .foregroundStyle(filled ? GT.actionInk : GT.onFelt)
            .fixedSize(horizontal: !stacks, vertical: true)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 12).padding(.vertical, 7)
            // As wide as "Practice", so the words beside it wrap alike in both languages.
            .frame(minWidth: stacks ? nil : 77, maxWidth: stacks ? .infinity : nil, minHeight: 36)
            .background {
                if filled { shape.fill(GT.actionFill) }
                else { shape.fill(GT.surface).overlay(shape.strokeBorder(GT.border, lineWidth: 1)) }
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
    }

    /// A diagram tile for the rows that teach no single skill.
    private func tile(_ symbol: String) -> some View {
        let shape = RoundedRectangle(cornerRadius: GT.Radius.tile, style: .continuous)
        return Image(systemName: symbol).font(.system(size: 18, weight: .semibold))
            .foregroundStyle(GT.cta)
            .frame(width: 64, height: 48)
            .background(GT.diagramHoney, in: shape)
            .overlay(shape.strokeBorder(GT.actionEdge, lineWidth: 1))
            .accessibilityHidden(true)
    }

    // MARK: Actions

    /// Every lesson stays open; one ahead of the suggested order asks first.
    private func open(_ node: CurriculumNode) {
        if model.state.nodes[node.id]?.cleared != true, mark(for: node) == nil,
           !Curriculum.unfinishedGroundwork(for: node, in: model.state).isEmpty {
            early = node
        } else {
            onOpenNode(node)
        }
    }

    /// The question `open(_:)` asks about `node`, on the row that opens it. It cannot sit on the
    /// Learn page: this list is pushed over that page, so the dialog would never appear. And
    /// iOS 26 points a dialog at the view that carries it.
    private func asksFirst(_ node: CurriculumNode, on row: some View) -> some View {
        row.confirmationDialog(language.text("앞 레슨부터 해 볼까요?", "Try an earlier lesson?"),
                               isPresented: Binding(get: { early?.id == node.id }, set: { if !$0 { early = nil } }),
                               titleVisibility: .visible, presenting: early?.id == node.id ? node : nil) { node in
            if let first = Curriculum.unfinishedGroundwork(for: node, in: model.state).first {
                Button(language.text("앞 레슨부터 시작", "Start the earlier one")) { onOpenNode(first) }
            }
            Button(language.text("그래도 이 레슨 시작", "Start this one anyway")) { onOpenNode(node) }
            Button(language.text("취소", "Cancel"), role: .cancel) {}
        } message: { node in
            Text(earlierLessonsNote(Curriculum.unfinishedGroundwork(for: node, in: model.state)))
        }
    }

    /// Names the lesson to start with. The name stands here and not on a button: the system
    /// dialog is about 180 pt wide, and this way both languages take four lines for every lesson.
    private func earlierLessonsNote(_ steps: [CurriculumNode]) -> String {
        guard let first = steps.first else { return "" }
        // A lesson and its later steps are one lesson in the list.
        let count = Set(steps.map(\.baseID)).count
        let name = learningNodeTitle(first, language: language)
        let ending = KO.endsInConsonant(name) ? "이에요." : "예요."
        let stop = name.hasSuffix("?") ? "" : "."
        return language.text(
            "이 레슨은 앞 레슨 \(count)개에서 배우는 내용을 써요.\n먼저 할 레슨은 ‘\(name)’\(ending)",
            "This lesson uses ideas from \(DrillTerms.count(count, " earlier lessons")).\nThe one to start with is “\(name)\(stop)”")
    }
}

func learningNodeTitle(_ node: CurriculumNode, language: LearningLanguage,
                       asChallenge: Bool = false) -> String {
    if !asChallenge, let concept = Curriculum.taughtConcept(of: node) {
        return skillNames(concept, language: language).lead
    }
    return language.text("섞어서 확인하기", "Mixed practice")
}

func learningNodeDescription(_ node: CurriculumNode, language: LearningLanguage,
                             asChallenge: Bool = false) -> String {
    if !asChallenge, let concept = Curriculum.taughtConcept(of: node) {
        return ConceptIntroduction.make(concept, language: language).why
    }
    return language.text("여러 주제를 새로운 상황에서 함께 써 봐요.", "Use several skills in a new spot.")
}
