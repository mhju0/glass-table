// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import SwiftUI
import StoreKit
import GlassTableDrills

/// Learn holds Progress as a pushed page (owner, 2026-12-02, structure S2).
enum Tab: Hashable { case learn, play, settings }

struct RootView: View {
    @State private var languageSettings = LanguageSettings()
    @State private var model = ProgressionModel()
    @AppStorage(AppAppearance.storageKey) private var appearance = AppAppearance.system
    @AppStorage(TableFelt.storageKey) private var feltChoice = TableFelt.green.rawValue
    @State private var tab: Tab = .learn
    @State private var learnRoute: [LearnRoute] = []
    @State private var showFreePlay = false
    @State private var showReview = false
    @State private var opensSkillReviewAfterCourse = false
    /// The skill a passed lesson's "연습" opens straight into.
    @State private var practiceConcept: Concept?
    @State private var showPlacement = false
    @State private var journey = BeginnerJourney()
    @State private var ratingMoment = RatingMoment()
    @State private var pendingOpeningFinishEpoch: UUID?
    @State private var pendingOpeningFinishResumed = false
    /// The guide's last page asked for a quick game: Play starts it once it is on screen.
    @State private var playsAfterOpening = false
    @State private var startsQuickGame = false
    @State private var homeIndicatorInset: CGFloat = 0
    /// Decided once per process, so the GRAC notice opens a cold launch only (D59).
    @State private var showRatingNotice = KoreanRating.showsLaunchNotice()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// D77: the chosen felt while it is still open to the learner, else 기본 초록.
    private var tableFelt: TableFelt {
        #if DEBUG
        if let demo = ProcessInfo.processInfo.environment["GT_DEMO_FELT"].flatMap(TableFelt.init(rawValue:)) {
            return demo
        }
        #endif
        return TableFelt.resolved(feltChoice, in: model.state)
    }

    var body: some View {
        Group {
            #if DEBUG
            if ProcessInfo.processInfo.environment["GT_DEMO_FELTS"] != nil {
                NavigationStack {
                    TableLookView()
                        .toolbar(.hidden, for: .navigationBar)
                }
            } else {
                rootContent
            }
            #else
            rootContent
            #endif
        }
        .onAppear { FeltAnnouncements.recordBaseline(in: model.state) }
        .onChange(of: model.saveError) { previous, current in
            if previous != nil, current == nil { routeSavedOpeningFinish() }
        }
        .onChange(of: model.epoch) { _, _ in
            pendingOpeningFinishEpoch = nil
            playsAfterOpening = false
        }
        .overlay {
            if showRatingNotice { RatingLaunchNotice().transition(.opacity) }
        }
        .task {
            if showRatingNotice, !KoreanRating.holdsNotice {
                try? await Task.sleep(for: .seconds(KoreanRating.noticeSeconds))
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25)) { showRatingNotice = false }
            }
            await KoreanRating.refreshStorefront()
        }
        .preferredColorScheme(model.isShowingBrandWelcome ? .dark : appearance.colorScheme)
        .environment(model)
        .environment(ratingMoment)
        .environment(languageSettings)
        .environment(\.learningLanguage, language)
        .environment(\.locale, Locale(identifier: language.rawValue))
        .environment(\.simpleQuestions, level != .playRegularly)
        .environment(\.homeIndicatorInset, homeIndicatorInset)
        .environment(\.tableFelt, tableFelt)
        .tint(GT.onFelt)
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom.rounded() } action: {
            homeIndicatorInset = $0
        }
    }

    #if DEBUG
    private static func unitADemo(_ start: String) -> UnitAProgress {
        let lesson: UnitALesson
        switch start {
        case "rankAndSuit", "a2": lesson = .rankAndSuit
        case "findPair", "a3": lesson = .findPair
        case "streets", "a4": lesson = .streets
        case "endings", "a5": lesson = .endings
        default: lesson = .privateCards
        }
        var progress = UnitAProgress()
        while progress.phase != .finished && (start == "finished" || progress.lesson != lesson) {
            let action: UnitAAction
            if let activity = progress.activity, activity.kind != .example, !progress.revealed {
                action = progress.selection == nil ? .select(0) : .submit
            } else {
                action = .advance
            }
            guard progress.apply(action) else { break }
        }
        return progress
    }
    #endif

    private var language: LearningLanguage { languageSettings.resolved }

    private var level: PlacementSelfReport {
        #if DEBUG
        // GT_DEMO_LEVEL=newToPoker|knowRules|playRegularly shows a level's screens
        // without writing a starting check into the test store.
        if let raw = ProcessInfo.processInfo.environment["GT_DEMO_LEVEL"],
           let level = PlacementSelfReport(rawValue: raw) { return level }
        #endif
        return model.state.level
    }

    @ViewBuilder
    private var rootContent: some View {
        Group {
            if model.unreadable != nil {
                // Spec §8.2: a store that exists but will not parse must never be
                // silently replaced with empty progress.
                StoreRecoveryView()
            } else if model.shouldPresentFirstLesson {
                FirstLessonView(context: .firstRun,
                                onFinish: { finishOpening() },
                                onPlay: { finishOpening(plays: true) },
                                onSkip: {
                                    if model.state.openingDismissed != true { _ = model.dismissFirstLesson(expectedEpoch: model.epoch) }
                                })
            } else {
                tabs
            }
        }
    }


    private func finishOpening(resumed: Bool = false, plays: Bool = false) {
        pendingOpeningFinishEpoch = model.epoch
        pendingOpeningFinishResumed = resumed
        playsAfterOpening = plays
        if model.completeFirstLesson(expectedEpoch: model.epoch) { routeSavedOpeningFinish() }
        else if model.saveError == nil {
            pendingOpeningFinishEpoch = nil
            playsAfterOpening = false
        }
    }

    private func routeSavedOpeningFinish() {
        guard pendingOpeningFinishEpoch == model.epoch,
              model.saveError == nil,
              model.state.firstLessonCompleted == true,
              model.state.pendingFirstLesson == nil else { return }
        pendingOpeningFinishEpoch = nil
        if playsAfterOpening {
            if pendingOpeningFinishResumed { journey.close(then: .play) } else { openPlay() }
            return
        }
        let next: BeginnerJourney.Step?
        if model.openingContinuesToUnitA, model.state.unitA != nil {
            next = .unitA
        } else {
            next = model.state.basicsLessonCompleted == true ? model.nextNode.map { .lesson($0) } : .basics
        }
        if pendingOpeningFinishResumed { journey.close(then: next) }
        else if let next { journey.present(next) }
    }

    /// A cover or sheet shown while the journey presents a matching step. A system
    /// dismissal (a swipe) closes the step without opening anything after it.
    private func showing(_ matches: @escaping (BeginnerJourney.Step) -> Bool) -> Binding<Bool> {
        Binding(get: { journey.presented.map(matches) ?? false },
                set: { if !$0, let shown = journey.presented, matches(shown) { journey.close(ifShowing: shown) } })
    }

    private var shownPairFollowUp: Binding<PairLessonFollowUpKind?> {
        Binding(get: {
            if case let .pairLessonFollowUp(kind)? = journey.presented { kind } else { nil }
        }, set: { value in
            if value == nil, case let .pairLessonFollowUp(kind)? = journey.presented {
                journey.close(ifShowing: .pairLessonFollowUp(kind))
            }
        })
    }

    private var shownLesson: Binding<CurriculumNode?> {
        Binding(get: { if case let .lesson(node)? = journey.presented { node } else { nil } },
                set: { if $0 == nil, case let .lesson(node)? = journey.presented { journey.close(ifShowing: .lesson(node)) } })
    }

    /// An item binding keeps the sheet's content stable while it slides away.
    private var shownInvitation: Binding<GuidedHandOffer?> {
        Binding(get: { if case let .invitation(node)? = journey.presented { GuidedHandOffer(lessonAfter: node) } else { nil } },
                set: { if $0 == nil, case let .invitation(node)? = journey.presented { journey.close(ifShowing: .invitation(lessonAfter: node)) } })
    }

    private func afterDismiss() {
        if journey.didDismiss() == .play { openPlay() }
    }

    private func openPlay() {
        tab = .play
        if playsAfterOpening {
            playsAfterOpening = false
            startsQuickGame = true
        }
    }

    /// Nothing lies over the tabs and nothing is about to open.
    private var tabsAreClear: Bool {
        journey.presented == nil && journey.queued == nil && !showFreePlay && !showReview
            && practiceConcept == nil && !showPlacement && !showRatingNotice
    }

    private func openCourseReview(_ scope: CourseReviewScope?) {
        let step = BeginnerJourney.Step.courseReview(scope)
        if journey.presented == nil { journey.present(step) }
        else { journey.close(then: step) }
    }

    private func startLessonFromCourseReview() {
        guard model.beginUnitA(expectedEpoch: model.epoch) else { return }
        journey.close(then: .unitA)
    }

    private func openTableCourse(_ unit: TableCourseUnit) {
        guard model.beginTableCourse(unit, expectedEpoch: model.epoch) else { return }
        let step = BeginnerJourney.Step.tableCourse(unit)
        if journey.presented == nil { journey.present(step) }
        else { journey.close(then: step) }
    }

    private func openUnitA() {
        if model.beginUnitA(expectedEpoch: model.epoch) { journey.present(.unitA) }
    }

    private func openUnitB() {
        if model.beginUnitB(expectedEpoch: model.epoch) { journey.present(.unitB) }
    }

    private func openPairLessonForUnitB() {
        guard journey.presented == .unitB, model.state.unitB?.phase == .pairLesson,
              model.beginPairLesson(expectedEpoch: model.epoch) else { return }
        journey.close(then: .unitBPairLesson)
    }

    private func returnFromUnitBPairLesson() {
        if journey.presented == .unitBPairLesson { journey.close(then: .unitB) }
    }

    private func openPairLesson() {
        if model.beginPairLesson(expectedEpoch: model.epoch) {
            journey.present(.pairLesson)
        }
    }

    private func openPairFollowUp(_ kind: PairLessonFollowUpKind) {
        let today = PairLessonFollowUpProgress.localDay(at: model.pairLessonNow)
        guard model.state.pairLessonFollowUp?.isAvailable(kind, on: today) == true else { return }
        journey.present(.pairLessonFollowUp(kind))
    }

    private var tabs: some View {
        TabView(selection: $tab) {
            NavigationStack(path: $learnRoute) {
                LearnView(onOpenNode: { journey.present(.lesson($0)) },
                          onOpenCourseReview: openCourseReview,
                          onStartNewReview: { journey.present(.courseReview($0, newQuestions: true)) },
                          onOpenPractice: { practiceConcept = $0 },
                          onChoosePractice: { showFreePlay = true },
                          onOpenBasics: { journey.present(.basics) },
                          onOpenUnitA: openUnitA,
                          onOpenUnitB: openUnitB,
                          onOpenTableCourse: openTableCourse,
                          onOpenPairLesson: openPairLesson,
                          onOpenPairFollowUp: openPairFollowUp,
                          onOpenGuidedHand: { journey.present(.guidedHand) },
                          onResumeOpening: { journey.present(.opening) },
                          onOpenSkillReview: { showReview = true },
                          onOpenPlay: { tab = .play },
                          onReturnToLearn: { learnRoute = [] })
                    .modifier(AsksForRating(atRest: tab == .learn && learnRoute.isEmpty && tabsAreClear))
                    .modifier(ProgressSaveNotice())
                    .toolbar(.hidden, for: .navigationBar)
            }
            .modifier(TabBarScrimAtLargeText())
            .tabItem { Label(language.text("배우기", "Learn"), systemImage: "point.topleft.down.to.point.bottomright.curvepath") }
            .tag(Tab.learn)

            NavigationStack {
                PlayView(isInFront: tab == .play && tabsAreClear, startsQuickGame: $startsQuickGame,
                         onResumeReview: { openCourseReview($0) })
                    .modifier(ProgressSaveNotice())
                    .toolbar(.hidden, for: .navigationBar)
            }
            .modifier(TabBarScrimAtLargeText())
            .tabItem { Label(language.text("플레이", "Play"), systemImage: "suit.spade.fill") }
            .tag(Tab.play)

            NavigationStack {
                SettingsView()
                    .modifier(ProgressSaveNotice())
                    .toolbar(.hidden, for: .navigationBar)
            }
            .modifier(TabBarScrimAtLargeText())
            .tabItem { Label(language.text("설정", "Settings"), systemImage: "gearshape.fill") }
            .tag(Tab.settings)
        }
        // Activities take the whole screen and leave only through their Close control;
        // each session saves its place, so closing never loses an answer.
        .fullScreenCover(isPresented: showing { $0 == .opening }, onDismiss: afterDismiss) {
            FirstLessonView(context: .resume, onFinish: { finishOpening(resumed: true) },
                            onPlay: { finishOpening(resumed: true, plays: true) }, onSkip: {
                if model.state.openingDismissed == true || model.dismissFirstLesson(expectedEpoch: model.epoch) { journey.close(ifShowing: .opening) }
            })
        }
        .fullScreenCover(item: shownLesson, onDismiss: afterDismiss) { node in
            NavigationStack {
                NodeSessionView(node: node, onOpenLesson: { journey.present(.lesson($0)) })
                    // A replacement inside the same cover must leave the old lesson state behind.
                    .id(node.id)
                    .modifier(ProgressSaveNotice())
            }.environment(model)
        }
        .fullScreenCover(isPresented: showing {
            if case .courseReview = $0 { return true }
            return false
        }, onDismiss: {
            afterDismiss()
            if opensSkillReviewAfterCourse {
                opensSkillReviewAfterCourse = false
                showReview = true
            }
        }) {
            NavigationStack {
                if case let .courseReview(scope, newQuestions)? = journey.presented {
                    CourseReviewView(initialScope: scope, startsNewQuestions: newQuestions, onStartLesson: startLessonFromCourseReview,
                                     onSkillReview: {
                                         opensSkillReviewAfterCourse = true
                                         journey.close()
                                     }, onPairReview: {
                                         journey.close(then: .pairLessonFollowUp(.review))
                                     })
                        .modifier(ProgressSaveNotice())
                }
            }.environment(model)
        }
        .fullScreenCover(isPresented: showing { $0 == .unitA }, onDismiss: afterDismiss) {
            NavigationStack {
                UnitAView(onReview: openCourseReview).modifier(ProgressSaveNotice())
            }.environment(model)
        }
        .fullScreenCover(isPresented: showing { $0 == .unitB }, onDismiss: afterDismiss) {
            NavigationStack {
                UnitBView(onOpenPair: openPairLessonForUnitB, onReview: openCourseReview)
                    .modifier(ProgressSaveNotice())
            }.environment(model)
        }
        .fullScreenCover(isPresented: showing {
            if case .tableCourse = $0 { return true }
            return false
        }, onDismiss: afterDismiss) {
            NavigationStack {
                if case let .tableCourse(unit)? = journey.presented {
                    TableCourseView(unit: unit, onContinue: openTableCourse, onReview: openCourseReview,
                                    onFreePlay: { journey.close(then: .play) })
                        .modifier(ProgressSaveNotice())
                }
            }.environment(model)
        }
        .fullScreenCover(isPresented: showing { $0 == .unitBPairLesson }, onDismiss: afterDismiss) {
            NavigationStack {
                PairLessonView(onClose: returnFromUnitBPairLesson).modifier(ProgressSaveNotice())
            }.environment(model)
        }
        .fullScreenCover(isPresented: showing { $0 == .pairLesson }, onDismiss: afterDismiss) {
            NavigationStack {
                PairLessonView().modifier(ProgressSaveNotice())
            }.environment(model)
        }
        .fullScreenCover(item: shownPairFollowUp, onDismiss: afterDismiss) { kind in
            NavigationStack {
                PairLessonView(followUpKind: kind).modifier(ProgressSaveNotice())
            }.environment(model)
        }
        .fullScreenCover(isPresented: showing { $0 == .basics }, onDismiss: afterDismiss) {
            HoldemBasicsView(onClose: { journey.close(ifShowing: .basics) },
                             onFinish: { startNext in
                                 model.completeBasicsLesson()
                                 journey.close(then: .invitation(lessonAfter: startNext ? model.nextNode : nil))
                             })
                .modifier(ProgressSaveNotice())
                .environment(model)
        }
        // Only an explicit choice moves on; swiping the sheet away just closes it.
        .sheet(item: shownInvitation, onDismiss: afterDismiss) { offer in
            GuidedHandInvitationView(continuesLessons: offer.lessonAfter != nil, onHand: {
                journey.close(then: .guidedHand)
            }, onContinue: {
                journey.close(then: offer.lessonAfter.map { .lesson($0) })
            })
        }
        .fullScreenCover(isPresented: showing { $0 == .guidedHand }, onDismiss: afterDismiss) {
            GuidedHandView(onClose: { journey.close(ifShowing: .guidedHand) }, onPlay: {
                journey.close(then: .play)
            })
        }
        .fullScreenCover(isPresented: $showFreePlay) {
            NavigationStack {
                FreePlayView().modifier(ProgressSaveNotice())
            }.environment(model)
        }
        .fullScreenCover(item: $practiceConcept) { concept in
            NavigationStack {
                FreePlayView(startConcept: concept).modifier(ProgressSaveNotice())
            }.environment(model)
        }
        // Snapshot the five most-overdue concepts and ask one question for each.
        .fullScreenCover(isPresented: $showReview) {
            NavigationStack {
                ReviewSessionView().modifier(ProgressSaveNotice())
            }
            .environment(model)
        }
        .sheet(isPresented: $showPlacement) { NavigationStack { PlacementView() } }
        .onAppear {
            #if DEBUG
            // Screenshot hooks, same pattern as M1's GT_DEMO_*: synthetic taps never
            // reach Simulator content, so any screen past the first tab is otherwise
            // unverifiable (spec §10.6).
            //   GT_DEMO_TAB=path|today|progress|records|settings (progress opens Learn's Progress page;
            //   records and activity open the same page on its Skills segment)
            //   GT_DEMO_NODE=<node id>   opens that node's session
            //   GT_DEMO_FREEPLAY=1 · GT_DEMO_SETTINGS=1
            let env = ProcessInfo.processInfo.environment
            var route: [LearnRoute] = []
            switch env["GT_DEMO_TAB"] {
            case "path", "today", "learn": tab = .learn
            case "progress": tab = .learn; route = [.progress]
            case "study": tab = .learn; route = [.study]
            case "lesson-results": tab = .learn; route = [.progress, .lessonResults]
            case "records", "activity": tab = .learn; route = [.progress]
            case "table", "play": tab = .play
            case "settings": tab = .settings
            default: break
            }
            if env["GT_DEMO_LEARN_ELECTIVES"] == "1" { tab = .learn; route = [.study] }
            // GT_DEMO_DAILY_DONE=1 marks today's hand solved; GT_DEMO_DAILY=1 opens it.
            if env["GT_DEMO_DAILY_DONE"] == "1", env["GT_TEST_STORE_ID"] != nil {
                tab = .learn
                model.completeDailyHand(day: model.courseReviewDay, expectedEpoch: model.epoch)
            }
            if env["GT_DEMO_DAILY"] == "1" { tab = .learn; route = [.daily(model.courseReviewDay)] }
            if env["GT_DEMO_TABLE"] != nil { tab = .play }
            if env["GT_DEMO_REPLAY"] != nil { tab = .learn; route = [.progress] }
            // On iOS 17 a page pushed while Learn is still appearing stays blank.
            if !route.isEmpty { Task { learnRoute = route } }
            if let id = env["GT_DEMO_NODE"], let node = Curriculum.node(id: id) { journey.present(.lesson(node)) }
            if env["GT_TEST_STORE_ID"].flatMap(UUID.init(uuidString:)) != nil,
               let start = env["GT_DEMO_UNIT_A"],
               model.beginUnitA(expectedEpoch: model.epoch, initial: Self.unitADemo(start)) {
                journey.present(.unitA)
            }
            if env["GT_TEST_STORE_ID"].flatMap(UUID.init(uuidString:)) != nil,
               let start = env["GT_DEMO_UNIT_B"], let lesson = UnitBLesson(rawValue: start),
               // Learn opens Unit B once Unit A is finished.
               model.beginUnitA(expectedEpoch: model.epoch, initial: Self.unitADemo("finished")),
               model.beginUnitBDemo(at: lesson, expectedEpoch: model.epoch) {
                journey.present(.unitB)
            }
            if env["GT_TEST_STORE_ID"].flatMap(UUID.init(uuidString:)) != nil,
               let sample = env["GT_DEMO_COURSE_REVIEW"] {
                if sample == "partial" || sample == "all" {
                    _ = model.beginUnitA(expectedEpoch: model.epoch,
                                         initial: Self.unitADemo(sample == "partial" ? "findPair" : "streets"))
                }
                if sample == "all" { _ = model.beginUnitBDemo(at: .twoPair, expectedEpoch: model.epoch) }
                journey.present(.courseReview(nil))
            }
            if env["GT_TEST_STORE_ID"].flatMap(UUID.init(uuidString:)) != nil,
               let raw = env["GT_DEMO_CORE_PATH"], let unit = TableCourseUnit(rawValue: raw) {
                _ = model.beginUnitA(expectedEpoch: model.epoch, initial: Self.unitADemo("finished"))
                _ = model.beginUnitBDemo(at: nil, expectedEpoch: model.epoch)
                _ = model.completeEarlierCoreDemo(before: unit, expectedEpoch: model.epoch)
            }
            // GT_DEMO_LEARN_AT=<lesson id>|complete saves the path up to that lesson and
            // stays on Learn, for the deck's returning-learner screenshots.
            if env["GT_TEST_STORE_ID"].flatMap(UUID.init(uuidString:)) != nil,
               let raw = env["GT_DEMO_LEARN_AT"] {
                let epoch = model.epoch
                if UnitALesson(rawValue: raw) != nil {
                    _ = model.beginUnitA(expectedEpoch: epoch, initial: Self.unitADemo(raw))
                } else {
                    _ = model.beginUnitA(expectedEpoch: epoch, initial: Self.unitADemo("finished"))
                    _ = model.beginUnitBDemo(at: UnitBLesson(rawValue: raw), expectedEpoch: epoch)
                    if let lesson = TableCourseLesson(rawValue: raw) {
                        _ = model.completeEarlierCoreDemo(before: lesson.unit, expectedEpoch: epoch)
                        _ = model.beginTableCourseDemo(lesson, expectedEpoch: epoch)
                    } else if raw == "complete" {
                        _ = model.completeEarlierCoreDemo(before: nil, expectedEpoch: epoch)
                    }
                }
                tab = .learn
            }
            if env["GT_TEST_STORE_ID"].flatMap(UUID.init(uuidString:)) != nil,
               let raw = env["GT_DEMO_TABLE_COURSE"], let lesson = TableCourseLesson(rawValue: raw),
               model.beginTableCourseDemo(lesson, expectedEpoch: model.epoch) {
                journey.present(.tableCourse(lesson.unit))
            }
            if env["GT_DEMO_FREEPLAY"] != nil { showFreePlay = true }
            if let raw = env["GT_DEMO_CONCEPT"], let concept = Concept(rawValue: raw) {
                if model.state.activeRound == nil {
                    _ = model.beginRound(concept: concept, seed: 0x6AA,
                                         expectedEpoch: model.epoch)
                    if let round = model.state.activeRound, round.introPhase != nil {
                        _ = model.advanceRoundIntroduction(roundID: round.id, skip: true,
                                                          expectedEpoch: model.epoch)
                    }
                }
                showFreePlay = true
            }
            if env["GT_DEMO_REVIEW"] != nil { showReview = true }
            if env["GT_DEMO_SETTINGS"] != nil { tab = .settings }
            if env["GT_DEMO_PLACEMENT"] != nil { showPlacement = true }
            if env["GT_DEMO_BASICS"] != nil { journey.present(.basics) }
            if env["GT_DEMO_GUIDED_INVITATION"] != nil { journey.present(.invitation(lessonAfter: model.nextNode)) }
            #endif
        }
    }
}

/// Asks for a rating one beat after the learner is back on a home screen. Opening anything
/// within that beat keeps the request for the next return. Apple shows the sheet at most
/// three times a year, and never in a TestFlight build.
struct AsksForRating: ViewModifier {
    @Environment(\.requestReview) private var requestReview
    @Environment(RatingMoment.self) private var moment: RatingMoment?
    let atRest: Bool

    func body(content: Content) -> some View {
        content.task(id: atRest && moment?.isDue == true) {
            guard atRest, moment?.isDue == true else { return }
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled, moment?.take() == true else { return }
            requestReview()
        }
    }
}

private struct GuidedHandOffer: Identifiable {
    let lessonAfter: CurriculumNode?
    var id: String { lessonAfter?.id ?? "" }
}

private struct GuidedHandInvitationView: View {
    @Environment(\.learningLanguage) private var language
    @Environment(\.dynamicTypeSize) private var textSize
    let continuesLessons: Bool
    let onHand: () -> Void
    let onContinue: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text(language.text("배운 걸 한 판에서 써 볼까요?", "Try the basics in a hand"))
                    .font(GT.title(24)).foregroundStyle(GT.ink)
                    .accessibilityIdentifier("guided-hand-invitation")
                Text(language.text("선택 사항이에요. 블라인드부터 카드 공개까지 함께 따라가거나 레슨을 계속할 수 있어요.",
                                   "Optional: play one hand from blinds to showdown, or go on with your lessons."))
                    .font(GT.body(17)).foregroundStyle(GT.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                if textSize.isAccessibilitySize { actions }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(GT.Space.sheet)
            // Clear the grabber, so the title does not crowd the top edge.
            .padding(.top, GT.Space.sheet)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            // Inset by the outline's width so the fill never paints over the side border.
            if !textSize.isAccessibilitySize {
                actions.padding(GT.Space.sheet).background { GT.glass.padding(.horizontal, 1) }
            }
        }
        .presentationDetents(textSize.isAccessibilitySize ? [.large] : [.medium, .large])
        // The same 10pt corners and outline as the app's own panels, one fill throughout.
        .presentationCornerRadius(GT.Radius.panel)
        .presentationBackground {
            RoundedRectangle(cornerRadius: GT.Radius.panel, style: .continuous)
                .fill(GT.glass)
                .overlay {
                    RoundedRectangle(cornerRadius: GT.Radius.panel, style: .continuous)
                        .strokeBorder(GT.border, lineWidth: 1)
                }
        }
        .gtSheetSurface()
    }
    private var actions: some View {
        VStack(spacing: 12) {
            PrimaryCTAButton(title: language.text("함께 한 판 해 보기", "Play a hand together"), action: onHand)
                .accessibilityIdentifier("guided-hand-invitation-start")
            GTChoiceButton(title: continuesLessons ? language.text("레슨 계속하기", "Continue lessons")
                                                    : language.text("지금은 닫기", "Close for now"),
                           minHeight: 52, action: onContinue)
                .accessibilityIdentifier("guided-hand-invitation-continue")
        }
    }
}

/// Spec §8.2. The bytes are preserved either way — recovery is the user's choice,
/// never a silent reset.
struct StoreRecoveryView: View {
    @Environment(ProgressionModel.self) private var model
    @Environment(\.learningLanguage) private var language
    @State private var importing = false
    @State private var fileFailure: ProgressFileFailure?
    @State private var importTask: Task<Void, Never>?
    @State private var importRequestID: UUID?
    @State private var isReadingImport = false

    var body: some View {
      ScrollView {
        VStack(alignment: .leading, spacing: 14) {
            Text(language.text("기록을 열 수 없어요", "Couldn't open your progress")).font(GT.title(20)).foregroundStyle(GT.onFelt)
            Text(language.text("저장된 파일을 읽을 수 없거나 더 새로운 앱 버전이 필요해요. 파일은 그대로 두었어요. 백업이 있으면 불러오고, 없으면 원본 파일을 보관한 뒤 새로 시작할 수 있어요.", "The file could not be read, or it needs a newer app. Your original file is unchanged. Import a backup, or keep a copy of the original before starting again."))
                .font(GT.body(13)).foregroundStyle(GT.onFeltSecondary)
                .lineSpacing(GT.Typography.explanationLineSpacing)
                .fixedSize(horizontal: false, vertical: true)
            PrimaryCTAButton(title: isReadingImport ? language.text("파일 확인 중", "Checking file") : language.text("백업 불러오기", "Import backup")) {
                importing = true
            }
            .disabled(isReadingImport)
            if let source = model.recoveryFileURL {
                ShareButton(file: source) {
                    Label(language.text("원본 파일 내보내기", "Export original file"), systemImage: "square.and.arrow.up")
                        .gtOutlinedLabel(fills: true)
                }
            }
            Button(language.text("새로 시작하기", "Start again")) {
                do { try model.resetProgress() }
                catch { fileFailure = .reset }
            }
                .buttonStyle(GTOutlinedAction(fills: true))
                .disabled(isReadingImport)
            Spacer()
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      }
        .background(FeltBackground())
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            switch result {
            case let .success(url):
                readImport(url)
            case let .failure(error):
                if !ProgressFileFailure.isCancellation(error) {
                    fileFailure = .read
                }
            }
        }
        .alert(item: $fileFailure) { failure in
            Alert(title: Text(ProgressFileFailure.title(in: language)), message: Text(failure.message(in: language)),
                  dismissButton: .default(Text(language.text("확인", "OK"))))
        }
        .onDisappear {
            importRequestID = nil
            importTask?.cancel()
            importTask = nil
        }
    }

    private func readImport(_ url: URL) {
        importTask?.cancel()
        let requestID = UUID()
        importRequestID = requestID
        isReadingImport = true
        let expectedEpoch = model.epoch
        let expectedRevision = model.state.revision
        importTask = Task {
            do {
                let prepared = try await ProgressFileReader.readAndValidate(
                    url, expectedEpoch: expectedEpoch, expectedRevision: expectedRevision)
                guard importRequestID == requestID else { return }
                try model.importPrepared(prepared)
            } catch {
                guard importRequestID == requestID,
                      !ProgressFileFailure.isCancellation(error) else { return }
                fileFailure = error is StoreError ? .importing(error) : .read
            }
            guard importRequestID == requestID else { return }
            isReadingImport = false
            importTask = nil
        }
    }
}


/// At accessibility sizes, large text that stops behind the floating glass tab bar mixes
/// with the tab names (F22). The bar itself is the system's and ignores a background, so
/// the tab's content gets an opaque felt strip where the bar sits. A page's last row
/// already ends above the bar, so nothing becomes unreachable.
private struct TabBarScrimAtLargeText: ViewModifier {
    @Environment(\.dynamicTypeSize) private var textSize

    func body(content: Content) -> some View {
        content.overlay(alignment: .bottom) {
            GeometryReader { proxy in
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    LinearGradient(colors: [GT.felt.opacity(0), GT.felt], startPoint: .top, endPoint: .bottom)
                        .frame(height: 16)
                    GT.felt.frame(height: max(0, proxy.safeAreaInsets.bottom - 16))
                }
                .ignoresSafeArea(edges: .bottom)
            }
            .opacity(textSize >= .accessibility3 ? 1 : 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}
