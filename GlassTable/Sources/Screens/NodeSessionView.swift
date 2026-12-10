// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import SwiftUI
import StoreKit
import GlassTableEngine
import GlassTableDrills

enum NodeSessionSeed {
    static func make(nodeID: String, conceptTotals: [Int]) -> UInt64 {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in nodeID.utf8 {
            hash ^= UInt64(byte)
            hash &*= 0x0000_0100_0000_01b3
        }
        let aggregate = conceptTotals.reduce(into: UInt64.zero) {
            $0 &+= UInt64($1)
        }
        let seed = hash &+ aggregate
        return nodeID == "u8-defend" ? LessonSessionSeed.variedDefend(seed) : seed
    }
}

private struct PendingDraftWrite: Equatable {
    let sessionID: String
    let ordinal: Int
    let input: SavedDrillDraftInput
    let epoch: UUID
    let guided: Bool
    init(sessionID: String, ordinal: Int, input: SavedDrillDraftInput,
         epoch: UUID, guided: Bool = false) {
        self.sessionID = sessionID; self.ordinal = ordinal
        self.input = input; self.epoch = epoch; self.guided = guided
    }
}

/// A quieter way on at the end of a summary: a plain underlined link, not another button.
private struct SummaryLink: View {
    let title: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).font(GT.body(16)).underline().foregroundStyle(GT.onFelt)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(GTPress())
    }
}

/// Runs one node: a fixed number of spots, then a summary that reports the result
/// back to the progression model.
///
/// Spec §4.2 — first exposure is *blocked*: the same concept several times in a row,
/// which acquires faster. A boss interleaves its whole mix instead, which is what
/// makes it evidence of transfer rather than fluency.
struct NodeSessionView: View {
    /// A learner who is not shown the 90% range leaves no calibration record.
    @Environment(\.simpleQuestions) private var simple
    @Environment(ProgressionModel.self) private var model
    @Environment(\.learningLanguage) private var language
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dismiss) private var dismiss
    @Environment(\.requestReview) private var requestReview
    @Environment(\.dynamicTypeSize) private var typeSize
    let node: CurriculumNode
    /// Leaves this lesson for another one, for the easier-lesson suggestion.
    var onOpenLesson: ((CurriculumNode) -> Void)? = nil

    @State private var index = 0
    @State private var missed = 0
    @State private var helped = 0
    @State private var evidence: [Concept: SessionEvidence] = [:]
    @State private var finished = false
    @State private var stage: Stage = .solo
    @State private var sessionSeed: UInt64?
    @State private var sessionConcepts: [Concept] = []
    @State private var sessionEpoch: UUID?
    @State private var timing = QuestionTiming()
    @State private var createdSessionID: String?
    @State private var pendingDraftTask: Task<Void, Never>?
    @State private var pendingDraft: PendingDraftWrite?
    @State private var explaining = false
    @State private var showdownPractice: ShowdownKickerPractice?
    /// Stages when the lesson opened, to show what rose by its end.
    @State private var tiersAtStart: [Concept: MasteryTier]?
    @State private var showsMarks = false

    private var questionReadyAt: TimeInterval? {
        get { timing.startedAt }
        nonmutating set {
            if let value = newValue, let key = timing.eligibleKey {
                timing.ready(key, uptime: value)
            } else { timing.clearClock() }
        }
    }
    private var eligibleQuestionKey: String? {
        get { timing.eligibleKey }
        nonmutating set {
            if let key = newValue { timing.beginNewQuestion(key) }
            else { timing.interrupt() }
        }
    }

    /// Spec §5.1 — every new concept opens the same way: watch it worked, do it with
    /// the scaffolding, then do it alone. Grading starts at `.solo` and only there.
    enum Stage { case show, together, solo }

    private var itemCount: Int { sessionConcepts.count }

    /// Seeded from the node id so a node's items are stable within a session but a
    /// *re-run* draws fresh spots — the generators make that free.
    private var baseSeed: UInt64 { sessionSeed ?? 0 }
    private var savedSession: NodeSessionSnapshot? {
        guard let session = model.state.activeNodeSession,
              session.nodeID == node.id else { return nil }
        return session
    }

    var body: some View {
        Group {
            if sessionConcepts.isEmpty {
                if model.state.activeNodeSession != nil { occupiedSession }
                else { ProgressView().tint(GT.onFelt) }
            }
            else if finished { summary }
            else if stage != .solo { teaching }
            else { current }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(FeltBackground())
        .environment(\.lessonCallFoldNumbers, node.kind == .drill(.callFold))
        .gtChrome(leading: { ChromeButton.close { finished ? closeSummary() : dismiss() } }, trailing: {
            if stage == .show, !finished, !sessionConcepts.isEmpty {
                ChromeTextButton(title: WalkthroughView.skipTitle(language)) {
                    advanceTeaching(skip: true)
                }
            }
        })
        .simultaneousGesture(DragGesture(minimumDistance: 45).onEnded { gesture in
            if (stage == .solo || stage == .together), gesture.startLocation.x < 24, gesture.translation.width > 80,
               abs(gesture.translation.height) < 60 { dismiss() }
        })
        .onAppear {
            if sessionEpoch == nil { sessionEpoch = model.epoch }
            if tiersAtStart == nil {
                tiersAtStart = Dictionary(uniqueKeysWithValues: Concept.allCases.map { ($0, model.record(for: $0).tier) })
            }
            guard sessionSeed == nil else { return }
            if let savedSession {
                restore(savedSession)
                return
            }
            guard beginSession() else { return }
            #if DEBUG
            let env = ProcessInfo.processInfo.environment
            if env["GT_DEMO_STAGE"] == "together" { stage = .together }
            if env["GT_DEMO_SESSION_COMPLETE"] != nil {
                for (concept, items) in Dictionary(grouping: sessionConcepts, by: { $0 }) {
                    evidence[concept] = SessionEvidence(attempted: items.count, spotOn: items.count)
                }
                let marks = questionMarks
                helped = marks.filter { $0 == .helped }.count
                missed = marks.filter { $0 == .wrong }.count
                finished = true
            }
            #endif
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                questionReadyAt = nil
                eligibleQuestionKey = nil
                pendingDraftTask?.cancel()
                if let write = pendingDraft {
                    if write.guided {
                        _ = model.saveNodeGuidedDraft(sessionID: write.sessionID,
                            input: write.input, expectedEpoch: write.epoch)
                    } else {
                        _ = model.saveNodeDraft(sessionID: write.sessionID,
                            ordinal: write.ordinal, input: write.input,
                            expectedEpoch: write.epoch)
                    }
                    pendingDraft = nil
                }
            }
        }
        .onChange(of: language) { _, _ in
            questionReadyAt = nil
            eligibleQuestionKey = nil
        }
        .onDisappear {
            questionReadyAt = nil
            eligibleQuestionKey = nil
            pendingDraftTask?.cancel()
            if let write = pendingDraft {
                if write.guided {
                    _ = model.saveNodeGuidedDraft(sessionID: write.sessionID,
                        input: write.input, expectedEpoch: write.epoch)
                } else {
                    _ = model.saveNodeDraft(sessionID: write.sessionID,
                        ordinal: write.ordinal, input: write.input, expectedEpoch: write.epoch)
                }
            }
            pendingDraft = nil
        }
    }

    private var occupiedSession: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(language.text("진행 중인 레슨이 있어요", "You have a lesson in progress"))
                .font(GT.title(22)).foregroundStyle(GT.onFelt)
            Text(language.text("지금까지 푼 답은 저장돼요. 이 레슨을 시작하면 이전 레슨의 남은 문제는 다시 시작해요.",
                               "Your answers are saved. Starting this lesson restarts the unfinished part of the other lesson."))
                .font(GT.body(14)).foregroundStyle(GT.onFeltSecondary)
            PrimaryCTAButton(title: language.text("이 레슨 시작", "Start this lesson")) {
                guard model.abandonNodeSession(expectedEpoch: sessionEpoch ?? model.epoch) else { return }
                let totals = Curriculum.concepts(of: node).map { model.seedCount(for: $0) }
                let seed = NodeSessionSeed.make(nodeID: node.id, conceptTotals: totals)
                guard model.beginNodeSession(node, seed: seed,
                                             expectedEpoch: sessionEpoch ?? model.epoch),
                      let savedSession else { return }
                createdSessionID = savedSession.id
                if savedSession.phase == .question {
                    eligibleQuestionKey = "\(savedSession.id):\(savedSession.ordinal)"
                }
                restore(savedSession)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    /// Starts a new session of this node. The seed follows the learner's answer counts,
    /// so a run after an earlier one deals different cards.
    @discardableResult
    private func beginSession() -> Bool {
        let totals = Curriculum.concepts(of: node).map { model.seedCount(for: $0) }
        let seed = NodeSessionSeed.make(nodeID: node.id, conceptTotals: totals)
        guard model.beginNodeSession(node, seed: seed,
                                     expectedEpoch: sessionEpoch ?? model.epoch),
              let savedSession else { return false }
        createdSessionID = savedSession.id
        if savedSession.phase == .question {
            eligibleQuestionKey = "\(savedSession.id):\(savedSession.ordinal)"
        }
        restore(savedSession)
        // First exposure to the concept this node teaches opens with the
        // walkthrough. A node the user has already met goes straight to drilling,
        // and 천천히 stays available from 기록 either way (spec §5.1).
        guard let taught = Curriculum.taughtConcept(of: node) else { return true }
        var seen = model.record(for: taught).total > 0
        #if DEBUG
        // A GT_DEMO_NODE capture wants the *drill*; the sweep reaches the teaching
        // stages through GT_DEMO_BEAT instead. Without this every `drill-…` entry
        // for a concept the demo state has not studied silently screenshotted the
        // walkthrough under a drill's name — which is how drill-rfi, drill-notation
        // and drill-callfold went unlooked-at.
        let env = ProcessInfo.processInfo.environment
        if env["GT_DEMO_NODE"] != nil, env["GT_DEMO_BEAT"] == nil { seen = true }
        #endif
        if seen && savedSession.phase == .show {
            _ = model.advanceNodeTeaching(sessionID: savedSession.id,
                skip: true, expectedEpoch: sessionEpoch ?? model.epoch)
            if let savedSession = self.savedSession { restore(savedSession) }
        }
        return true
    }

    private func restore(_ session: NodeSessionSnapshot) {
        sessionSeed = session.seed
        sessionConcepts = session.scheduledConcepts.compactMap(Concept.init(rawValue:))
        index = session.ordinal
        evidence = [:]
        for item in session.answers {
            guard let concept = Concept(rawValue: item.concept) else { continue }
            evidence[concept, default: SessionEvidence()].record(
                spotOn: item.answer.countedBand == .spotOn,
                assisted: item.answer.isAssisted)
        }
        helped = session.answers.filter(\.answer.isAssisted).count
        missed = session.answers.filter {
            !$0.answer.isAssisted && $0.answer.countedBand != .spotOn
        }.count
        finished = session.phase == .finished
        switch session.phase {
        case .show: stage = .show
        case .together: stage = .together
        case .question, .reveal, .finished: stage = .solo
        }
        questionReadyAt = nil
    }

    /// The second question with help on a first visit: the hint stays one tap away,
    /// and the answer is saved as practice with help rather than graded.
    private var isHelpedQuestion: Bool {
        guard stage == .solo, !finished, index == 0, let savedSession,
              savedSession.formatVersion >= 2, savedSession.phase == .question,
              Curriculum.taughtConcept(of: node) != nil else { return false }
        return model.helpUsed(.lesson, sessionID: savedSession.id, ordinal: 0)
    }

    /// The concept this node introduces — what the teaching stages are about.
    private var taughtConcept: Concept {
        Curriculum.taughtConcept(of: node) ?? Curriculum.concepts(of: node)[0]
    }

    @ViewBuilder
    private var teaching: some View {
        switch stage {
        case .show:
            // 보여주기: the app solves one out loud. The user answers nothing.
            let w = Walkthrough.make(concept: taughtConcept, seed: baseSeed, index: 0,
                                     language: language)
            let introduction = ConceptIntroduction.make(taughtConcept, language: language)
            WalkthroughView(title: introduction.title, concept: taughtConcept, purpose: introduction.why,
                            beats: w.beats, rows: w.rows,
                            initialIndex: savedSession?.showBeatIndex ?? 0,
                            onStep: { next in
                                guard let savedSession else { return false }
                                return model.setNodeShowBeat(sessionID: savedSession.id,
                                    index: next, expectedEpoch: sessionEpoch ?? model.epoch)
                            },
                            onFinish: { advanceTeaching(skip: false) })
        case .together:
            // 함께 풀기: a *different* spot, the user answers, and the full reasoning
            // is one tap away via 힌트 — which is never penalised because nothing here
            // is graded. Only .solo records anything (spec §5.1).
            ConceptDrillView(concept: taughtConcept, seed: baseSeed, index: 1,
                             progressText: language.text("함께 풀기", "Try together"),
                             restoredAnswer: savedSession?.guidedAnswer,
                             initialDraft: savedSession?.guidedDraft?.input,
                             showsContextualHint: true,
                             onDraft: { input in
                guard let savedSession else { return }
                pendingDraftTask?.cancel()
                let write = PendingDraftWrite(sessionID: savedSession.id, ordinal: 0,
                    input: input, epoch: sessionEpoch ?? model.epoch, guided: true)
                pendingDraft = write
                pendingDraftTask = Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(200))
                    guard !Task.isCancelled, pendingDraft == write else { return }
                    _ = model.saveNodeGuidedDraft(sessionID: write.sessionID,
                        input: write.input, expectedEpoch: write.epoch)
                    pendingDraft = nil
                }
            }, onCommit: { outcome in
                guard let savedSession, let input = outcome.submittedInput,
                      let inputData = try? JSONEncoder().encode(input),
                      let revealData = try? JSONEncoder().encode(DrillStoredReveal(outcome))
                else { return false }
                let committed = model.commitNodeGuidedAnswer(sessionID: savedSession.id,
                    band: outcome.band, input: inputData, reveal: revealData,
                    expectedEpoch: sessionEpoch ?? model.epoch)
                if committed { pendingDraftTask?.cancel(); pendingDraft = nil }
                return committed
            }) { _ in
                advanceTeaching(skip: false)
            }
        case .solo:
            EmptyView()
        }
    }

    private func advanceTeaching(skip: Bool) {
        guard let savedSession,
              model.advanceNodeTeaching(sessionID: savedSession.id, skip: skip,
                  expectedEpoch: sessionEpoch ?? model.epoch),
              let updated = self.savedSession else { return }
        if updated.phase == .question, createdSessionID == updated.id {
            eligibleQuestionKey = "\(updated.id):\(updated.ordinal)"
        }
        restore(updated)
    }

    private var current: some View {
        // Indices 0 and 1 are reserved for 보여주기 and 함께 풀기, so the graded items
        // are never a spot the user has already been walked through.
        let concept = sessionConcepts[index]
        let spotIndex = index + 2
        let restoredAnswer = savedSession?.phase == .reveal
            ? savedSession?.answers.last?.answer : nil
        let help = savedSession.map { session in
            DrillHelp(isUsed: model.helpUsed(.lesson, sessionID: session.id, ordinal: index),
                      mark: { model.markHelpUsed(.lesson, sessionID: session.id, ordinal: index,
                                                 expectedEpoch: sessionEpoch ?? model.epoch) })
        }
        return ConceptDrillView(concept: concept, seed: baseSeed, index: spotIndex,
                         level: savedSession?.level(at: index) ?? .learn,
                         progressText: isHelpedQuestion
                             ? language.text("힌트와 함께 한 번 더", "Once more, with the hint")
                             : "\(index + 1)/\(itemCount)",
                         restoredAnswer: restoredAnswer,
                         initialDraft: savedSession?.draft?.input,
                         help: help,
                         // A lesson passes only on answers given alone (D47).
                         chartStartsFolded: true,
                         onDraft: { input in
            guard let savedSession else { return }
            pendingDraftTask?.cancel()
            let write = PendingDraftWrite(sessionID: savedSession.id, ordinal: index,
                input: input, epoch: sessionEpoch ?? model.epoch)
            pendingDraft = write
            pendingDraftTask = Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(200))
                guard !Task.isCancelled, pendingDraft == write else { return }
                _ = model.saveNodeDraft(sessionID: write.sessionID, ordinal: write.ordinal,
                    input: write.input, expectedEpoch: write.epoch)
                pendingDraft = nil
            }
        }, onQuestionReady: {
            if questionReadyAt == nil,
               eligibleQuestionKey == "\(savedSession?.id ?? ""):\(index)",
               savedSession?.phase == .question, savedSession?.ordinal == index,
               scenePhase == .active {
                questionReadyAt = ProcessInfo.processInfo.systemUptime
            }
        }, onCommit: { outcome in
            guard let savedSession, let input = outcome.submittedInput,
                  let inputData = try? JSONEncoder().encode(input),
                  let revealData = try? JSONEncoder().encode(DrillStoredReveal(outcome))
            else { return false }
            let committed = model.commitNodeAnswer(sessionID: savedSession.id,
                attemptID: "node:\(savedSession.id):\(index)", ordinal: index,
                band: outcome.band, input: inputData, reveal: revealData,
                language: language,
                eligibleSeconds: timing.elapsed(for: "\(savedSession.id):\(index)",
                    at: ProcessInfo.processInfo.systemUptime),
                interval: simple ? nil : outcome.interval, evLoss: outcome.evLoss,
                expectedEpoch: sessionEpoch ?? model.epoch)
            if committed {
                pendingDraftTask?.cancel()
                pendingDraft = nil
                if let updated = self.savedSession { restore(updated) }
            }
            return committed
        }, onAnswer: { _ in
            guard let savedSession,
                  model.nextNodeQuestion(sessionID: savedSession.id, afterOrdinal: index,
                      expectedEpoch: sessionEpoch ?? model.epoch),
                  let updated = self.savedSession else { return }
            if updated.phase == .question {
                eligibleQuestionKey = "\(updated.id):\(updated.ordinal)"
            }
            restore(updated)
        })
        .safeAreaInset(edge: .top, spacing: 0) {
            // The drill header draws its own segments beside the count (F08); only the
            // one-off "once more, with the hint" question keeps this bar.
            if isHelpedQuestion {
                LessonProgressSegments(total: itemCount, current: index,
                                       completed: Set(0..<(savedSession?.answers.count ?? 0)))
                    .padding(.horizontal, GT.Space.edge)
                    .padding(.vertical, GT.Space.compact)
                    .background(GT.felt)
            }
        }
        .task(id: "\(savedSession?.id ?? ""):\(index):\(savedSession?.phase.rawValue ?? "")") {
            guard questionReadyAt == nil else { return }
            await Task.yield()
            if concept != .rangeAdvantage,
               eligibleQuestionKey == "\(savedSession?.id ?? ""):\(index)",
               savedSession?.phase == .question, savedSession?.ordinal == index,
               scenePhase == .active { questionReadyAt = ProcessInfo.processInfo.systemUptime }
        }
    }

    private var summary: some View {
        let marks = questionMarks
        let right = marks.filter { $0 == .right }.count
        let passed = PassMark.passes(right: right, questions: itemCount)
        // A clear is never taken back, so a cleared node that missed the mark this
        // time was passed on an earlier run.
        let passedBefore = !passed && model.state.nodes[node.id]?.cleared == true
        let nextAfterPass = passed && onOpenLesson != nil ? model.nextNode : nil
        let nextLesson = nextAfterPass?.id == node.id ? nil : nextAfterPass
        return ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(summaryTitle(passed: passed, passedBefore: passedBefore))
                    .font(GT.title(24)).foregroundStyle(GT.onFelt)
                Text(learningNodeTitle(node, language: language))
                    .font(GT.title(20)).foregroundStyle(GT.onFelt)
                if passed {
                    if !completionOutcome.isEmpty || !stageRises.isEmpty {
                        CompletionHeader(outcome: completionOutcome, rises: stageRises)
                    }
                }
                Text(summaryDetail(right: right, passed: passed, passedBefore: passedBefore))
                    .font(GT.body(16)).foregroundStyle(GT.onFeltSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                if !passed, let missedLine = missedLine(marks) {
                    Text(missedLine)
                        .font(GT.semibold(16)).foregroundStyle(GT.onFelt)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("summary-missed")
                }
                DisclosureGroup(isExpanded: $showsMarks) {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(Array(marks.enumerated()), id: \.offset) { ordinal, mark in
                            markRow(mark, ordinal: ordinal)
                        }
                    }
                    .padding(.top, 6)
                } label: {
                    Text(language.text("문제별 결과 보기", "See each question"))
                        .font(GT.semibold(16)).foregroundStyle(GT.onFelt)
                        .frame(minHeight: 44, alignment: .leading)
                }
                .tint(GT.onFelt)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("summary-marks-toggle")
                Text(language.text("푼 답은 기록과 복습에 그대로 남아요.",
                                   "Your answers still count in Records and reviews."))
                    .font(GT.body(14)).foregroundStyle(GT.onFeltSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                let milestones = self.milestones
                if let first = milestones.first {
                    MilestoneShareSection(milestone: first, date: milestoneDate)
                        .padding(.vertical, 4)
                }
                if missed * 2 > itemCount - helped, onOpenLesson != nil,
                   let easier = Curriculum.easierLesson(than: node) {
                    VStack(alignment: .leading, spacing: 10) {
                        LessonPairedText(
                            korean: ["앞 레슨을 먼저 해 봐도 좋아요.", "지금 레슨은 언제든 다시 열 수 있어요."],
                            english: ["Try an earlier lesson first.", "You can come back here anytime."]
                        )
                        .font(GT.body(15)).foregroundStyle(GT.onFelt)
                        SummaryLink(title: language.text("‘\(learningNodeTitle(easier, language: language))’ 해 보기",
                                                         "Try “\(learningNodeTitle(easier, language: language))”")) {
                            leaveSummary(for: easier)
                        }
                        .accessibilityIdentifier("summary-easier")
                    }
                }
                if model.state.offersSkipAhead, onOpenLesson != nil,
                   let challenge = Curriculum.skipAheadChallenge(after: node, in: model.state) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(language.text("세 레슨을 연달아 깔끔하게 풀었어요. 이 트랙이 쉽다면 섞어 풀기 한 번으로 건너뛸 수 있어요.",
                                           "Three clean lessons in a row. If this track feels easy, one mixed round lets you skip the rest of it."))
                            .font(GT.body(15)).foregroundStyle(GT.onFelt)
                            .fixedSize(horizontal: false, vertical: true)
                        SecondaryCTAButton(title: language.text("짧은 도전으로 건너뛰기",
                                                                "Skip ahead with a quick challenge")) {
                            leaveSummary(for: challenge)
                        }
                        .accessibilityIdentifier("summary-skip-ahead")
                    }
                }
                if let nextLesson {
                    // Finishing used to end on "Done" alone and send the learner back to
                    // find their own way. The next lesson is one tap from here.
                    PrimaryCTAButton(title: language.text("다음 레슨 시작", "Start next lesson"),
                                     detail: learningNodeTitle(nextLesson, language: language)) {
                        leaveSummary(for: nextLesson)
                    }
                    .accessibilityIdentifier("summary-next-lesson")
                } else if passed {
                    PrimaryCTAButton(title: language.text("완료", "Done"), action: finishSummary)
                } else {
                    PrimaryCTAButton(title: language.text("다른 카드로 다시 하기", "Try again with new cards"),
                                     action: retry)
                        .accessibilityIdentifier("summary-retry")
                }
                if let savedSession, let practice = ShowdownKickerPractice(following: savedSession) {
                    VStack(alignment: .leading, spacing: GT.Space.compact) {
                        Text(language.text("새 카드로 키커를 한 번 더 비교해요. 레슨 점수는 그대로예요.",
                                           "Compare kickers on a new hand. Your lesson score stays the same."))
                            .font(GT.body(15)).foregroundStyle(GT.onFeltSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                        SummaryLink(title: language.text("한 문제 더 풀기", "Try one more hand")) {
                            showdownPractice = practice
                        }
                        .accessibilityIdentifier("summary-showdown-practice")
                    }
                }
                if !passed {
                    if Curriculum.taughtConcept(of: node) != nil {
                        SecondaryCTAButton(title: language.text("설명 다시 보기", "Read the explanation again")) {
                            explaining = true
                        }
                        .accessibilityIdentifier("summary-explain")
                    }
                    if onOpenLesson != nil,
                       let next = Curriculum.suggestedLesson(in: model.state, skipping: node) {
                        SummaryLink(title: language.text("그래도 다음 레슨으로",
                                                         "Go on to the next lesson anyway")) {
                            leaveSummary(for: next)
                        }
                        .accessibilityIdentifier("summary-go-on")
                    }
                }
                if !passed || nextLesson != nil {
                    if passed {
                        SecondaryCTAButton(title: language.text("완료", "Done"), action: finishSummary)
                            .accessibilityIdentifier("summary-done")
                    } else {
                        SummaryLink(title: language.text("완료", "Done"), action: finishSummary)
                            .accessibilityIdentifier("summary-done")
                    }
                }
            }
            .gtContentEdge()
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .sheet(isPresented: $explaining) {
            if let taught = Curriculum.taughtConcept(of: node) {
                ConceptExplainView(concept: taught) { explaining = false }
            }
        }
        .sheet(item: $showdownPractice) { practice in
            ShowdownKickerPracticeView(spot: practice.spot)
        }
    }

    /// The sentence under "이제 할 수 있어요". A node lesson has no authored outcome, so it
    /// names the skill it taught.
    private var completionOutcome: String {
        // Node lessons have no authored outcome; their skill names are questions, which
        // would read oddly after "You can now". The header then shows only stage rises.
        Curriculum.taughtConcept(of: node) == nil
            ? language.text("여러 기술을 섞어 써 봤어요.", "You used several skills together.")
            : ""
    }

    /// Skills whose stage rose since the lesson opened.
    private var stageRises: [StageRise] {
        #if DEBUG
        if ProcessInfo.processInfo.environment["GT_DEMO_SESSION_TIER"] != nil {
            return [StageRise(concept: Curriculum.taughtConcept(of: node) ?? .potOdds, from: .attempted, to: .familiar)]
        }
        #endif
        guard let before = tiersAtStart else { return [] }
        return Curriculum.concepts(of: node).reduce(into: [StageRise]()) { rises, concept in
            let now = model.record(for: concept).tier
            if let old = before[concept], now > old, !rises.contains(where: { $0.concept == concept }) {
                rises.append(StageRise(concept: concept, from: old, to: now))
            }
        }
    }

    /// How one question of the finished session went.
    private enum QuestionMark { case helped, right, wrong }

    /// In question order. Only an answer given alone and exactly right counts as right.
    private var questionMarks: [QuestionMark] {
        #if DEBUG
        // GT_DEMO_SESSION_MARKS spells a demo result, one letter per question:
        // h with the hint, r right, w wrong. A plain demo session is all right.
        let env = ProcessInfo.processInfo.environment
        if let demo = env["GT_DEMO_SESSION_MARKS"] {
            return demo.map { $0 == "h" ? .helped : $0 == "r" ? .right : .wrong }
        }
        if env["GT_DEMO_SESSION_COMPLETE"] != nil {
            return Array(repeating: .right, count: itemCount)
        }
        #endif
        return (savedSession?.answers ?? []).map {
            $0.answer.isAssisted ? .helped : $0.answer.countedBand == .spotOn ? .right : .wrong
        }
    }

    private func markRow(_ mark: QuestionMark, ordinal: Int) -> some View {
        let (symbol, label, ink): (String, String, Color) = switch mark {
        case .right: ("checkmark.circle.fill", language.text("맞힘", "Right"), GTBand.spotOnInk)
        case .wrong: ("xmark.circle.fill", language.text("틀림", "Wrong"), GTBand.offInk)
        case .helped: ("questionmark.circle.fill", language.text("힌트와 함께", "With the hint"),
                       GT.onFeltSecondary)
        }
        let question = Text(language.text("문제 \(ordinal + 1)", "Question \(ordinal + 1)"))
            .font(GT.body(15)).foregroundStyle(GT.onFelt)
        let result = Text(label).font(GT.title(15)).foregroundStyle(ink)
        return HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: symbol).foregroundStyle(ink).accessibilityHidden(true)
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 2) { question; result }
            } else {
                question
                Spacer(minLength: 8)
                result
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        // Unbordered, since a border marks a control. The green needs this lighter
        // fill to keep 4.5:1; on the felt panel tint it measured 4.46.
        .background(GT.glass, in: RoundedRectangle(cornerRadius: GT.Radius.control, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("summary-mark-\(ordinal)")
    }

    /// Which questions went wrong, in the learner's own order.
    private func missedLine(_ marks: [QuestionMark]) -> String? {
        let numbers = marks.enumerated().filter { $0.element == .wrong }.map { $0.offset + 1 }
        guard !numbers.isEmpty else { return nil }
        let list = numbers.map(String.init).joined(separator: ", ")
        return language.text("놓친 문제: \(list). 설명을 다시 보고 새 카드로 풀어 봐요.",
                             "You missed \(numbers.count == 1 ? "question" : "questions") \(list). Read the explanation again, then try new cards.")
    }

    private func summaryTitle(passed: Bool, passedBefore: Bool) -> String {
        if passed {
            if case .boss = node.kind { return language.text("도전 통과", "Challenge passed") }
            return language.text("레슨 통과", "Lesson passed")
        }
        return passedBefore ? language.text("이번에는 통과하지 못했어요", "Not passed this time")
            : language.text("아직 통과 전이에요", "Not passed yet")
    }

    private func summaryDetail(right: Int, passed: Bool, passedBefore: Bool) -> String {
        let score = language.text("\(itemCount)문제 중 \(right)문제를 맞혔어요.",
                                  "You got \(right) of \(itemCount) right.")
        if passed { return score }
        let required = PassMark.required(questions: itemCount)
        let need = language.text(" 통과하려면 \(required)문제가 필요해요.", " You need \(required) to pass.")
        let earlier = passedBefore
            ? language.text(" 앞서 통과한 기록은 그대로예요.", " Your earlier pass still stands.") : ""
        return score + need + earlier
    }

    /// Leaves the finished session for another lesson or challenge.
    private func leaveSummary(for other: CurriculumNode) {
        if let savedSession {
            _ = model.dismissFinishedNodeSession(sessionID: savedSession.id,
                expectedEpoch: sessionEpoch ?? model.epoch)
        }
        onOpenLesson?(other)
    }

    /// Runs this node again with new cards. Every answer just given is already saved.
    private func retry() {
        guard let savedSession,
              model.dismissFinishedNodeSession(sessionID: savedSession.id,
                  expectedEpoch: sessionEpoch ?? model.epoch) else { return }
        beginSession()
    }

    private func finishSummary() {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        if RatingPrompt.shouldRequest(milestones: milestones, version: version) {
            RatingPrompt.markRequested(version: version)
            requestReview()
        }
        if let savedSession {
            _ = model.dismissFinishedNodeSession(sessionID: savedSession.id,
                expectedEpoch: sessionEpoch ?? model.epoch)
        }
        dismiss()
    }

    /// Closing the summary ends the lesson as Done does, without the rating prompt.
    private func closeSummary() {
        if let savedSession {
            _ = model.dismissFinishedNodeSession(sessionID: savedSession.id,
                expectedEpoch: sessionEpoch ?? model.epoch)
        }
        dismiss()
    }

    /// Read from saved progress, so a relaunch into this summary shows the same ones.
    private var milestones: [LearningMilestone] {
        #if DEBUG
        switch ProcessInfo.processInfo.environment["GT_DEMO_MILESTONE"] {
        case "unit": return [.trackFinished(.basics)]
        case "mastered": return [.skillMastered(.potOdds)]
        default: break
        }
        #endif
        guard let savedSession else { return [] }
        return LearningMilestone.reached(in: savedSession, state: model.state)
    }

    private var milestoneDate: Date {
        savedSession?.answers.map(\.answer.submittedAt).max() ?? Date()
    }

}

/// Unlimited practice on any single concept, no node and no grading pressure
/// (spec §7.1: no caps, ever).
///
/// Doubles as 오늘's 복습 flow: same player, the picker just narrowed to the due
/// concepts. Answers record through the same path either way, which is what clears
/// an item off the review queue.
struct FreePlayView: View {
    /// A learner who is not shown the 90% range leaves no calibration record.
    @Environment(\.simpleQuestions) private var simple
    @Environment(ProgressionModel.self) private var model
    @Environment(\.learningLanguage) private var language
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dismiss) private var dismiss
    private var title: String { language.text("연습", "Practice") }
    private var blurb: String {
        language.text("횟수 제한은 없어요. 아무거나 골라서 원하는 만큼 푸세요.",
                      "No limits. Pick any skill and practice as much as you like.")
    }
    var concepts = Curriculum.tracks.flatMap(\.concepts)
    /// Shown in place of the roster when `concepts` runs dry — the 복습 flow ends by
    /// emptying its own list, which must read as finishing, not as a broken screen.
    var emptyText: String?
    /// Opens straight into this skill's round, as a passed lesson's "연습" does.
    var startConcept: Concept?
    @State private var concept: Concept?
    @State private var index = 0
    /// Progress-salted at pick time, the same fresh-spots rule as a node re-run
    /// (§4.2): a fixed seed replayed the identical question sequence every visit.
    @State private var seed: UInt64 = 0x5EED
    @State private var sessionEpoch: UUID?
    @State private var introStage: NodeSessionView.Stage?
    @State private var timing = QuestionTiming()
    @State private var createdRoundID: String?
    @State private var pendingDraftTask: Task<Void, Never>?
    @State private var pendingDraft: PendingDraftWrite?

    private var questionReadyAt: TimeInterval? {
        get { timing.startedAt }
        nonmutating set {
            if let value = newValue, let key = timing.eligibleKey {
                timing.ready(key, uptime: value)
            } else { timing.clearClock() }
        }
    }
    private var eligibleQuestionKey: String? {
        get { timing.eligibleKey }
        nonmutating set {
            if let key = newValue { timing.beginNewQuestion(key) }
            else { timing.interrupt() }
        }
    }

    private var activeRound: PracticeRound? { model.state.activeRound }

    var body: some View {
        Group {
            if let concept, let introStage {
                intro(for: concept, stage: introStage)
            } else if let concept, let round = activeRound,
               round.concept == concept.rawValue {
                if round.phase == .finished {
                    roundSummary(round)
                } else {
                    let restored = round.phase == .reveal ? round.answers.last : nil
                    ConceptDrillView(concept: concept, seed: round.seed,
                                     index: round.ordinal + 2,
                                     level: round.level(at: round.ordinal),
                                     progressText: "\(round.ordinal + 1)/\(round.questionCount)",
                                     restoredAnswer: restored,
                                     initialDraft: round.draft?.input,
                                     help: DrillHelp(
                                        isUsed: model.helpUsed(.round, sessionID: round.id,
                                                               ordinal: round.ordinal),
                                        mark: { model.markHelpUsed(.round, sessionID: round.id,
                                            ordinal: round.ordinal,
                                            expectedEpoch: sessionEpoch ?? model.epoch) }),
                                     onDraft: { input in
                        pendingDraftTask?.cancel()
                        let write = PendingDraftWrite(sessionID: round.id,
                            ordinal: round.ordinal, input: input,
                            epoch: sessionEpoch ?? model.epoch)
                        pendingDraft = write
                        pendingDraftTask = Task { @MainActor in
                            try? await Task.sleep(for: .milliseconds(200))
                            guard !Task.isCancelled, pendingDraft == write else { return }
                            _ = model.saveRoundDraft(roundID: write.sessionID,
                                ordinal: write.ordinal, input: write.input,
                                expectedEpoch: write.epoch)
                            pendingDraft = nil
                        }
                    }, onQuestionReady: {
                        if questionReadyAt == nil,
                           eligibleQuestionKey == "\(round.id):\(round.ordinal)",
                           activeRound?.id == round.id,
                           activeRound?.ordinal == round.ordinal,
                           activeRound?.phase == .question, introStage == nil,
                           scenePhase == .active {
                            questionReadyAt = ProcessInfo.processInfo.systemUptime
                        }
                    }, onCommit: { result in
                        guard let input = result.submittedInput,
                              let inputData = try? JSONEncoder().encode(input),
                              let revealData = try? JSONEncoder().encode(DrillStoredReveal(result))
                        else { return false }
                        let committed = model.commitRoundAnswer(roundID: round.id,
                            attemptID: "round:\(round.id):\(round.ordinal)",
                            ordinal: round.ordinal, band: result.band,
                            language: language.rawValue, assisted: false,
                            input: inputData, reveal: revealData,
                            eligibleSeconds: timing.elapsed(
                                for: "\(round.id):\(round.ordinal)",
                                at: ProcessInfo.processInfo.systemUptime),
                            interval: simple ? nil : result.interval, evLoss: result.evLoss,
                            expectedEpoch: sessionEpoch ?? model.epoch)
                        if committed {
                            pendingDraftTask?.cancel()
                            pendingDraft = nil
                        }
                        return committed
                    }, onAnswer: { _ in
                        guard model.nextRoundQuestion(roundID: round.id,
                            afterOrdinal: round.ordinal,
                            expectedEpoch: sessionEpoch ?? model.epoch) else { return }
                        if let updated = activeRound, updated.phase == .question {
                            eligibleQuestionKey = "\(updated.id):\(updated.ordinal)"
                        }
                    })
                    .task(id: "\(round.id):\(round.ordinal):\(round.phase.rawValue):\(introStage == nil)") {
                        guard questionReadyAt == nil else { return }
                        await Task.yield()
                        if concept != .rangeAdvantage,
                           eligibleQuestionKey == "\(round.id):\(round.ordinal)",
                           activeRound?.id == round.id, activeRound?.ordinal == round.ordinal,
                           activeRound?.phase == .question, introStage == nil,
                           scenePhase == .active {
                            questionReadyAt = ProcessInfo.processInfo.systemUptime
                        }
                    }
                }
            } else {
                picker
            }
        }
        .background(FeltBackground())
        // Two different jobs, so two different arrows: at the picker the button leaves
        // free play altogether, inside a drill it only steps back to the picker.
        .gtChrome(leading: {
            if concept == nil { ChromeButton.close { dismiss() } }
            else { ChromeButton.back(language.text("드릴 바꾸기", "Change skill")) {
                concept = nil
            } }
        }, trailing: {
            if let concept, introStage == .show {
                ChromeTextButton(title: WalkthroughView.skipTitle(language)) { finishIntro(concept) }
            }
        })
        .simultaneousGesture(DragGesture(minimumDistance: 45).onEnded { gesture in
            if introStage == nil, gesture.startLocation.x < 24, gesture.translation.width > 80,
               abs(gesture.translation.height) < 60 { dismiss() }
        })
        .onAppear {
            if sessionEpoch == nil { sessionEpoch = model.epoch }
            if let round = activeRound,
               let activeConcept = Concept(rawValue: round.concept) {
                concept = activeConcept
                seed = round.seed
                prepareIntro(for: activeConcept)
            }
            if let startConcept, concept != startConcept || activeRound?.phase == .finished {
                if let round = activeRound, round.phase == .finished,
                   !model.dismissFinishedRound(roundID: round.id, expectedEpoch: sessionEpoch ?? model.epoch) { return }
                start(startConcept)
            }
        }
        .onChange(of: activeRound?.ordinal) { _, _ in
            questionReadyAt = nil
        }
        .onChange(of: activeRound?.phase) { _, _ in
            questionReadyAt = nil
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                questionReadyAt = nil
                eligibleQuestionKey = nil
                pendingDraftTask?.cancel()
                if let write = pendingDraft {
                    if write.guided {
                        _ = model.saveRoundGuidedDraft(roundID: write.sessionID,
                            input: write.input, expectedEpoch: write.epoch)
                    } else {
                        _ = model.saveRoundDraft(roundID: write.sessionID,
                            ordinal: write.ordinal, input: write.input,
                            expectedEpoch: write.epoch)
                    }
                    pendingDraft = nil
                }
            }
        }
        .onChange(of: language) { _, _ in
            questionReadyAt = nil
            eligibleQuestionKey = nil
        }
        .onDisappear {
            questionReadyAt = nil
            eligibleQuestionKey = nil
            pendingDraftTask?.cancel()
            if let write = pendingDraft {
                if write.guided {
                    _ = model.saveRoundGuidedDraft(roundID: write.sessionID,
                        input: write.input, expectedEpoch: write.epoch)
                } else {
                    _ = model.saveRoundDraft(roundID: write.sessionID,
                        ordinal: write.ordinal, input: write.input,
                        expectedEpoch: write.epoch)
                }
            }
            pendingDraft = nil
        }
    }

    @ViewBuilder
    private func intro(for concept: Concept, stage: NodeSessionView.Stage) -> some View {
        let introduction = ConceptIntroduction.make(concept, language: language)
        switch stage {
        case .show:
            let worked = Walkthrough.make(concept: concept, seed: seed, index: 0,
                                          language: language)
            WalkthroughView(title: introduction.title, concept: concept, purpose: introduction.why,
                            beats: worked.beats,
                            rows: worked.rows,
                            initialIndex: activeRound?.showBeatIndex ?? 0,
                            onStep: { next in
                                guard let round = activeRound else { return false }
                                return model.setRoundShowBeat(roundID: round.id,
                                    index: next, expectedEpoch: sessionEpoch ?? model.epoch)
                            },
                            onFinish: {
                                guard let round = activeRound,
                                      model.advanceRoundIntroduction(roundID: round.id,
                                          skip: false,
                                          expectedEpoch: sessionEpoch ?? model.epoch)
                                else { return }
                                introStage = .together
                            })
        case .together:
            ConceptDrillView(concept: concept, seed: seed, index: 1,
                progressText: language.text("함께 연습", "Try together"),
                restoredAnswer: activeRound?.guidedAnswer,
                initialDraft: activeRound?.guidedDraft?.input,
                showsContextualHint: true,
                onDraft: { input in
                    guard let round = activeRound else { return }
                    pendingDraftTask?.cancel()
                    let write = PendingDraftWrite(sessionID: round.id, ordinal: 0,
                        input: input, epoch: sessionEpoch ?? model.epoch, guided: true)
                    pendingDraft = write
                    pendingDraftTask = Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(200))
                        guard !Task.isCancelled, pendingDraft == write else { return }
                        _ = model.saveRoundGuidedDraft(roundID: write.sessionID,
                            input: write.input, expectedEpoch: write.epoch)
                        pendingDraft = nil
                    }
                }, onCommit: { outcome in
                    guard let round = activeRound, let input = outcome.submittedInput,
                          let inputData = try? JSONEncoder().encode(input),
                          let revealData = try? JSONEncoder().encode(DrillStoredReveal(outcome))
                    else { return false }
                    let committed = model.commitRoundGuidedAnswer(roundID: round.id,
                        band: outcome.band, input: inputData, reveal: revealData,
                        expectedEpoch: sessionEpoch ?? model.epoch)
                    if committed { pendingDraftTask?.cancel(); pendingDraft = nil }
                    return committed
                }) { _ in
                finishIntro(concept)
            }
        case .solo:
            EmptyView()
        }
    }

    private func prepareIntro(for concept: Concept) {
        guard activeRound?.concept == concept.rawValue else { introStage = nil; return }
        switch activeRound?.introPhase {
        case .show: introStage = .show
        case .together: introStage = .together
        case nil: introStage = nil
        }
    }

    private func finishIntro(_ concept: Concept) {
        guard let round = activeRound, round.concept == concept.rawValue,
              model.advanceRoundIntroduction(roundID: round.id, skip: true,
                  expectedEpoch: sessionEpoch ?? model.epoch) else { return }
        introStage = nil
        questionReadyAt = nil
        if createdRoundID == round.id {
            eligibleQuestionKey = "\(round.id):\(round.ordinal)"
        }
    }

    private func roundSummary(_ round: PracticeRound) -> some View {
        let topic = Concept(rawValue: round.concept).map {
            skillNames($0, language: language).lead
        } ?? language.text("연습", "Practice")
        return ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(language.text("연습을 마쳤어요", "Practice complete"))
                    .font(GT.title(24)).foregroundStyle(GT.onFelt)
                Text(topic).font(GT.title(20)).foregroundStyle(GT.onFelt)
                Text(language.text("\(round.answers.count)문제를 풀었어요. 다른 카드로 한 번 더 해봐도 좋아요.",
                                   "You finished \(round.answers.count) questions. Try the same idea with different cards."))
                    .font(GT.body(16)).foregroundStyle(GT.onFeltSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                PrimaryCTAButton(title: language.text("다섯 문제 더", "Another five")) {
                    guard model.dismissFinishedRound(roundID: round.id,
                          expectedEpoch: sessionEpoch ?? model.epoch),
                          let concept = Concept(rawValue: round.concept) else { return }
                    _ = model.beginRound(concept: concept,
                        seed: 0x5EED &+ UInt64(model.seedCount(for: concept)),
                        expectedEpoch: sessionEpoch ?? model.epoch)
                    if let newRound = activeRound {
                        createdRoundID = newRound.id
                        if newRound.introPhase == nil {
                            eligibleQuestionKey = "\(newRound.id):\(newRound.ordinal)"
                        }
                    }
                    seed = model.state.activeRound?.seed ?? seed
                }
                SecondaryCTAButton(title: language.text("다른 개념 고르기", "Choose another skill")) {
                    guard model.dismissFinishedRound(roundID: round.id,
                        expectedEpoch: sessionEpoch ?? model.epoch) else { return }
                    concept = nil
                }
            }
            .padding(20)
        }
    }

    private var picker: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Text(title).font(GT.title(22)).foregroundStyle(GT.onFelt)
                    .padding(.bottom, 4)
                Text(concepts.isEmpty ? (emptyText ?? blurb) : blurb)
                    .font(GT.body(12)).foregroundStyle(GT.onFeltSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 8)
                if let activeRound,
                   let activeConcept = Concept(rawValue: activeRound.concept) {
                    Button {
                        concept = activeConcept
                    } label: {
                        Text(language.text("이어 풀기 · \(conceptTitle(activeConcept))",
                                           "Resume · \(ConceptIntroduction.make(activeConcept, language: language).title)"))
                            .font(GT.semibold(16))
                            .frame(maxWidth: .infinity, minHeight: 52)
                    }
                    .buttonStyle(GTPress())
                    .gtCard(radius: 14)
                }
                ForEach(Curriculum.tracks) { track in
                    let skills = track.concepts.filter(concepts.contains)
                    if !skills.isEmpty {
                        Text(track.id.title(in: language)).font(GT.title(17)).foregroundStyle(GT.onFelt)
                            .padding(.top, 10)
                            .accessibilityAddTraits(.isHeader)
                    }
                    ForEach(skills, id: \.self) { c in skillCard(c) }
                }
            }
            .gtContentEdge()
        }
    }

    /// Opens this skill's round, replacing a round left open on another skill.
    private func start(_ c: Concept) {
        if let activeRound, activeRound.concept != c.rawValue {
            guard model.abandonRound(roundID: activeRound.id,
                expectedEpoch: sessionEpoch ?? model.epoch) else { return }
        }
        if model.state.activeRound == nil {
            guard model.beginRound(concept: c,
                seed: 0x5EED &+ UInt64(model.seedCount(for: c)),
                expectedEpoch: sessionEpoch ?? model.epoch) else { return }
            if let newRound = activeRound {
                createdRoundID = newRound.id
                if newRound.introPhase == nil {
                    eligibleQuestionKey = "\(newRound.id):\(newRound.ordinal)"
                }
            }
        }
        concept = c
        seed = model.state.activeRound?.seed ?? seed
        prepareIntro(for: c)
        questionReadyAt = nil
    }

    private func skillCard(_ c: Concept) -> some View {
                    Button { start(c) } label: {
                        HStack(spacing: 12) {
                            SkillGlyph(concept: c)
                            VStack(alignment: .leading, spacing: 2) {
                                let names = skillNames(c, language: language)
                                Text(names.lead)
                                    .font(GT.title(15)).foregroundStyle(GT.ink)
                                    .fixedSize(horizontal: false, vertical: true)
                                Text(names.tag).font(GT.semibold(12)).foregroundStyle(GT.mint)
                                Text(conceptBlurb(c, language: language)).font(GT.body(13))
                                    .foregroundStyle(GT.inkMuted)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(GT.inkMuted)
                        }
                        .gtInset(GT.Space.card, firstText: .title(15))
                        .frame(maxWidth: .infinity)
                        .gtCard(radius: 14)
                    }
                    .buttonStyle(GTPress())
                    .accessibilityIdentifier("skill-\(c.rawValue)")
    }
}

/// A fixed due-review snapshot. Each concept appears once, every committed answer is
/// persisted immediately, and the session ends after at most five questions.
struct ReviewSessionView: View {
    /// A learner who is not shown the 90% range leaves no calibration record.
    @Environment(\.simpleQuestions) private var simple
    @Environment(ProgressionModel.self) private var model
    @Environment(\.learningLanguage) private var language
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dismiss) private var dismiss
    @State private var queue: [Concept] = []
    @State private var index = 0
    @State private var outcomes: [Concept: GradeBand] = [:]
    @State private var helpedConcepts: Set<Concept> = []
    @State private var seed: UInt64 = 0
    @State private var initialized = false
    @State private var finished = false
    @State private var sessionEpoch: UUID?
    @State private var timing = QuestionTiming()
    @State private var pendingDraftTask: Task<Void, Never>?
    @State private var pendingDraft: PendingDraftWrite?

    private var questionReadyAt: TimeInterval? {
        get { timing.startedAt }
        nonmutating set {
            if let value = newValue, let key = timing.eligibleKey {
                timing.ready(key, uptime: value)
            } else { timing.clearClock() }
        }
    }
    private var eligibleQuestionKey: String? {
        get { timing.eligibleKey }
        nonmutating set {
            if let key = newValue { timing.beginNewQuestion(key) }
            else { timing.interrupt() }
        }
    }

    private var savedSession: ReviewSessionSnapshot? { model.state.activeReviewSession }

    var body: some View {
        Group {
            if !initialized {
                ProgressView().tint(GT.onFelt)
            } else if finished || queue.isEmpty {
                summary
            } else if let session = savedSession {
                let concept = queue[index]
                let spotIndex = index + 2
                let restored = session.phase == .reveal ? session.answers.last?.answer : nil
                ConceptDrillView(concept: concept, seed: session.seed, index: spotIndex,
                                 level: session.level(at: index),
                                 progressText: language.text("복습 \(index + 1)/\(queue.count)",
                                                             "Review \(index + 1)/\(queue.count)"),
                                 restoredAnswer: restored,
                                 initialDraft: session.draft?.input,
                                 help: DrillHelp(
                                    isUsed: model.helpUsed(.review, sessionID: session.id,
                                                           ordinal: index),
                                    mark: { model.markHelpUsed(.review, sessionID: session.id,
                                        ordinal: index,
                                        expectedEpoch: sessionEpoch ?? model.epoch) }),
                                 onDraft: { input in
                    pendingDraftTask?.cancel()
                    let write = PendingDraftWrite(sessionID: session.id, ordinal: index,
                        input: input, epoch: sessionEpoch ?? model.epoch)
                    pendingDraft = write
                    pendingDraftTask = Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(200))
                        guard !Task.isCancelled, pendingDraft == write else { return }
                        _ = model.saveReviewDraft(sessionID: write.sessionID,
                            ordinal: write.ordinal, input: write.input,
                            expectedEpoch: write.epoch)
                        pendingDraft = nil
                    }
                }, onQuestionReady: {
                    if questionReadyAt == nil,
                       eligibleQuestionKey == "\(session.id):\(session.ordinal)",
                       savedSession?.id == session.id,
                       savedSession?.ordinal == session.ordinal,
                       savedSession?.phase == .question, scenePhase == .active {
                        questionReadyAt = ProcessInfo.processInfo.systemUptime
                    }
                },
                                 onCommit: { outcome in
                    guard let input = outcome.submittedInput,
                          let inputData = try? JSONEncoder().encode(input),
                          let revealData = try? JSONEncoder().encode(DrillStoredReveal(outcome))
                    else { return false }
                    let committed = model.commitReviewAnswer(sessionID: session.id,
                        attemptID: "review:\(session.id):\(index)", ordinal: index,
                        band: outcome.band, input: inputData, reveal: revealData,
                        language: language, interval: simple ? nil : outcome.interval, evLoss: outcome.evLoss,
                        eligibleSeconds: timing.elapsed(
                            for: "\(session.id):\(session.ordinal)",
                            at: ProcessInfo.processInfo.systemUptime),
                        expectedEpoch: sessionEpoch ?? model.epoch)
                    if committed {
                        pendingDraftTask?.cancel()
                        pendingDraft = nil
                        if let updated = savedSession { restore(updated) }
                    }
                    return committed
                }, onAnswer: { _ in
                    guard model.nextReviewQuestion(sessionID: session.id,
                        afterOrdinal: index, expectedEpoch: sessionEpoch ?? model.epoch),
                        let updated = savedSession else { return }
                    if updated.phase == .question {
                        eligibleQuestionKey = "\(updated.id):\(updated.ordinal)"
                    }
                    restore(updated)
                })
                .task(id: "\(session.id):\(session.ordinal):\(session.phase.rawValue)") {
                    guard questionReadyAt == nil else { return }
                    await Task.yield()
                    if concept != .rangeAdvantage,
                       eligibleQuestionKey == "\(session.id):\(session.ordinal)",
                       savedSession?.id == session.id,
                       savedSession?.ordinal == session.ordinal,
                       savedSession?.phase == .question,
                       scenePhase == .active {
                        questionReadyAt = ProcessInfo.processInfo.systemUptime
                    }
                }
            } else {
                ProgressView().tint(GT.onFelt)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(FeltBackground())
        .gtChrome(leading: { ChromeButton.close { dismiss() } })
        .simultaneousGesture(DragGesture(minimumDistance: 45).onEnded { gesture in
            if gesture.startLocation.x < 24, gesture.translation.width > 80,
               abs(gesture.translation.height) < 60 { dismiss() }
        })
        .onAppear {
            if sessionEpoch == nil { sessionEpoch = model.epoch }
            guard !initialized else { return }
            if let savedSession { restore(savedSession) }
            else {
                queue = model.reviewSessionConcepts()
                if !queue.isEmpty {
                    seed = reviewSeed(queue)
                    if model.beginReviewSession(seed: seed,
                        expectedEpoch: sessionEpoch ?? model.epoch), let savedSession {
                        eligibleQuestionKey = "\(savedSession.id):\(savedSession.ordinal)"
                        restore(savedSession)
                    }
                }
            }
            initialized = true
            #if DEBUG
            if ProcessInfo.processInfo.environment["GT_DEMO_REVIEW_COMPLETE"] != nil {
                for concept in queue { outcomes[concept] = .spotOn }
                finished = true
            }
            #endif
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                questionReadyAt = nil
                eligibleQuestionKey = nil
                pendingDraftTask?.cancel()
                if let write = pendingDraft {
                    _ = model.saveReviewDraft(sessionID: write.sessionID, ordinal: write.ordinal,
                        input: write.input, expectedEpoch: write.epoch)
                    pendingDraft = nil
                }
            }
        }
        .onChange(of: language) { _, _ in
            questionReadyAt = nil
            eligibleQuestionKey = nil
        }
        .onDisappear {
            questionReadyAt = nil
            eligibleQuestionKey = nil
            pendingDraftTask?.cancel()
            if let write = pendingDraft {
                _ = model.saveReviewDraft(sessionID: write.sessionID, ordinal: write.ordinal,
                    input: write.input, expectedEpoch: write.epoch)
            }
            pendingDraft = nil
        }
    }

    private func restore(_ session: ReviewSessionSnapshot) {
        queue = session.scheduledConcepts.compactMap(Concept.init(rawValue:))
        seed = session.seed
        index = session.ordinal
        outcomes = Dictionary(uniqueKeysWithValues: session.answers.compactMap { graded in
            guard let concept = Concept(rawValue: graded.concept),
                  let band = GradeBand(rawValue: graded.answer.band) else { return nil }
            return (concept, band)
        })
        helpedConcepts = Set(session.answers.compactMap { graded in
            graded.answer.isAssisted ? Concept(rawValue: graded.concept) : nil
        })
        finished = session.phase == .finished
        questionReadyAt = nil
    }

    private var summary: some View {
        return ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(queue.isEmpty
                     ? language.text("지금 복습할 문제가 없어요", "No reviews due now")
                     : language.text("복습을 마쳤어요", "Review complete"))
                    .font(GT.title(24)).foregroundStyle(GT.onFelt)
                Text(queue.isEmpty
                     ? language.text("지금 복습할 개념이 없어요.", "No skills are due right now.")
                     : language.text("복습한 기술 \(queue.count)개예요.",
                                     "\(queue.count) \(queue.count == 1 ? "skill" : "skills") reviewed."))
                    .font(GT.body(15)).foregroundStyle(GT.onFeltSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                if !queue.isEmpty {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(queue.enumerated()), id: \.offset) { position, concept in
                            reviewResultRow(concept)
                            if position < queue.count - 1 { Divider().overlay(GT.border) }
                        }
                    }
                    .padding(GT.Space.card)
                    .background(GT.glass, in: RoundedRectangle(cornerRadius: GT.Radius.panel, style: .continuous))
                    .accessibilityIdentifier("review-results")
                }
                PrimaryCTAButton(title: language.text("학습으로 돌아가기", "Back to Learn")) {
                    if let savedSession, savedSession.phase == .finished {
                        guard model.dismissFinishedReviewSession(sessionID: savedSession.id,
                            expectedEpoch: sessionEpoch ?? model.epoch) else { return }
                    }
                    dismiss()
                }
            }
            .gtContentEdge()
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    /// One reviewed skill: how it went and when it is due again (F12).
    private func reviewResultRow(_ concept: Concept) -> some View {
        let right = outcomes[concept] == .spotOn
        let helped = helpedConcepts.contains(concept)
        let result = helped ? language.text("힌트와 함께", "With the hint")
            : right ? language.text("맞힘", "Right") : language.text("틀림", "Wrong")
        let symbol = helped ? "questionmark.circle.fill" : right ? "checkmark.circle.fill" : "xmark.circle.fill"
        let ink = helped ? GT.onFeltSecondary : right ? GTBand.spotOnInk : GTBand.offInk
        let due = model.record(for: concept).review.due.flatMap { $0 > Date() ? $0 : nil }.map {
            language.text("다음 복습: \($0.formatted(Self.dueStyle.locale(Locale(identifier: "ko"))))",
                          "Next review: \($0.formatted(Self.dueStyle.locale(Locale(identifier: "en"))))")
        }
        return VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: symbol).foregroundStyle(ink).accessibilityHidden(true)
                Text(skillNames(concept, language: language).lead).font(GT.semibold(16)).foregroundStyle(GT.onFelt)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Text(result).font(GT.title(15)).foregroundStyle(ink)
            }
            if let due {
                Text(due).font(GT.body(14)).foregroundStyle(GT.onFeltSecondary)
                    .padding(.leading, 28)
            }
        }
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("review-result-\(concept.rawValue)")
    }

    private static let dueStyle = Date.FormatStyle().month(.wide).day()

    private func reviewSeed(_ concepts: [Concept]) -> UInt64 {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for concept in concepts {
            for byte in concept.rawValue.utf8 {
                hash ^= UInt64(byte)
                hash &*= 0x0000_0100_0000_01b3
            }
            hash &+= UInt64(model.seedCount(for: concept))
        }
        return hash
    }
}
