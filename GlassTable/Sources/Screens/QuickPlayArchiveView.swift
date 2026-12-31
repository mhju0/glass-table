// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import SwiftUI
import GlassTableDrills
import GlassTableEngine

/// Settled hands to look back on: saved games, newest first, or the hands the long table's
/// rest card offers. A long table saves no games, so it hands over the hands themselves.
struct QuickPlayArchiveView: View {
    @Environment(\.learningLanguage) private var language
    @Environment(ProgressionModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    let sessions: [QuickPlaySession]
    var hands: [PracticeTableState] = []
    let epoch: UUID
    let onClose: () -> Void
    @State private var openGames: Set<String> = []
    @State private var selectedHand: ArchivedHandSelection?
    @State private var showsCoach = false
    @State private var pendingHand: PracticeTableState?
    @State private var reviewChoiceHand: PracticeTableState?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: GT.Space.section) {
                    if sessions.isEmpty { visit } else { games }
                }
                .foregroundStyle(GT.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
                .gtContentEdge()
            }
            .accessibilityIdentifier("quick-game-scroll")
            .background(FeltBackground())
            .gtChrome(leading: {
                ChromeButton.close {
                    pendingHand = nil
                    onClose()
                }.accessibilityIdentifier("quick-game-close")
            })
            .modifier(FreePlayQuestReviewNotice(isPresented: Binding(
                get: { reviewChoiceHand != nil },
                set: { if !$0 { reviewChoiceHand = nil } }
            ), onReview: {
                if let hand = reviewChoiceHand { openHand(hand) }
            }))
            .modifier(ProgressSaveNotice())
            .fullScreenCover(item: $selectedHand) { hand in
                FreePlayReviewSheet(table: hand.table, review: hand.review, onNext: nil,
                                    onDetail: { showsCoach = true }, returnsToList: true,
                                    onClose: { selectedHand = nil })
                    .fullScreenCover(isPresented: $showsCoach) {
                        FreeTableHandCoachView(table: hand.table, sessionID: hand.sessionID) { showsCoach = false }
                    }
            }
            .onChange(of: model.saveError != nil) { _, failed in
                guard !failed, let pendingHand else { return }
                guard model.state.tableState?.handID == pendingHand.handID else {
                    self.pendingHand = nil
                    return
                }
                openHand(pendingHand)
            }
            .onChange(of: model.epoch) { _, _ in
                pendingHand = nil
                selectedHand = nil
                onClose()
            }
            .onDisappear { pendingHand = nil }
        }
        .accessibilityIdentifier(sessions.isEmpty ? "free-rest-hands" : "quick-game-review")
    }

    // MARK: Hands from this visit

    @ViewBuilder private var visit: some View {
        VStack(alignment: .leading, spacing: GT.Space.compact) {
            title(language.text("돌아볼 만한 핸드", "Worth another look"))
            note(language.text("초보자 차트가 다른 선택을 권한 핸드예요.\n핸드를 누르면 그때 한 선택부터 돌아봐요.",
                               "The beginner chart suggests another choice.\nTap a hand to look back at your choice."))
        }
        ReviewHandList(hands: hands, marksRisky: false, onOpen: choose)
    }

    // MARK: Saved games

    @ViewBuilder private var games: some View {
        let newestFirst = Array(sessions.reversed())
        title(language.text("게임 돌아보기", "Game review"))
        if let newest = newestFirst.first { game(newest, isNewest: true) }
        if newestFirst.count > 1 {
            VStack(alignment: .leading, spacing: GT.Space.compact) {
                SectionLabel(text: language.text("이전 게임", "Earlier games"), onDark: false)
                ForEach(newestFirst.dropFirst()) { session in
                    DisclosureGroup(isExpanded: isOpen(session.id)) {
                        game(session, isNewest: false).padding(.bottom, GT.Space.related)
                    } label: {
                        // Two lines in both languages; on one, English ran over more often.
                        VStack(alignment: .leading, spacing: 2) {
                            Text(status(session))
                            Text(outcome(session)).font(GT.body(14).monospacedDigit())
                                .foregroundStyle(GT.inkSecondary)
                        }
                    }
                    .gtDisclosure()
                }
            }
        }
        note(language.text("마친 게임은 최대 20개까지, 진행 중인 게임은 따로 보관해요. 새 기록이 쌓이면 풀던 연습 문제가 없는 게임 중 가장 오래된 기록부터 지워요.",
                           "Up to 20 ended games stay here, plus the current one. The oldest goes first, unless it has an unfinished practice question."))
            .accessibilityIdentifier("quick-game-retention")
    }

    private func isOpen(_ id: String) -> Binding<Bool> {
        Binding(get: { openGames.contains(id) },
                set: { if $0 { openGames.insert(id) } else { openGames.remove(id) } })
    }

    private func game(_ session: QuickPlaySession, isNewest: Bool) -> some View {
        let metrics = session.metrics
        let first = session.coverageStartHandNumber + 1
        let last = first + metrics.hands - 1
        let range = last > first ? "\(first)–\(last)" : "\(first)"
        return VStack(alignment: .leading, spacing: GT.Space.related) {
            VStack(alignment: .leading, spacing: 4) {
                if isNewest {
                    Text(status(session)).font(GT.title(22)).accessibilityAddTraits(.isHeader)
                    Text(outcome(session)).font(GT.semibold(17).monospacedDigit())
                }
                note(language.text("저장된 핸드 \(range)", last > first ? "Saved hands \(range)" : "Saved hand \(range)"))
                    .accessibilityIdentifier("quick-game-coverage")
                if first > 1 {
                    note(language.text("이 게임의 이전 핸드는 저장되지 않았어요. 아래 수치는 저장된 핸드만 포함해요.",
                                       "Earlier hands of this game weren't saved. These counts cover saved hands only."))
                }
                if isNewest {
                    note(language.text("핸드를 누르면 그때 한 선택부터 돌아봐요.", "Tap a hand to look back at your choice."))
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            ReviewHandList(hands: session.hands, onOpen: choose)
            Text(QuickPlayRecapWords.headline(folds: metrics.folds, checks: metrics.checks,
                calls: metrics.calls, bets: metrics.bets, raises: metrics.raises, language: language))
                .font(GT.semibold(16)).fixedSize(horizontal: false, vertical: true)
                .padding(.top, GT.Space.compact)
                .accessibilityIdentifier("quick-game-headline")
            // D75: every style is shown once the game ends. A game left early closes its
            // table, so its styles are named here.
            if session.endReason != nil, let last = session.hands.last {
                metric(language.text("상대 스타일", "Opponents' styles"), opponentStyles(last))
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("quick-game-styles")
            }
            DisclosureGroup(language.text("자세한 수치", "More numbers")) {
                numbers(metrics).padding(.bottom, GT.Space.related)
            }
            .gtDisclosure()
        }
    }

    private func numbers(_ metrics: QuickPlayMetrics) -> some View {
        VStack(alignment: .leading, spacing: GT.Space.related) {
            metric(language.text("칩 변화", "Chip change"), FreeTableWords.net(metrics.netChips, language: language))
            metric(language.text("직접 참여한 핸드 / 저장된 핸드", "Hands you chose to play / saved hands"),
                   "\(metrics.voluntaryEntries) / \(metrics.hands)")
            metric(language.text("프리플랍에서 올린 핸드 / 참여한 핸드", "Raised before the flop / hands played"),
                   EnteredHandsText.raisesAmongEntries(raises: metrics.preflopRaises, entries: metrics.voluntaryEntries,
                                                       language: language))
            metric(language.text("내 행동 \(metrics.decisions)번", "Your \(DrillTerms.count(metrics.decisions, " actions"))"),
                   language.text("폴드 \(metrics.folds) · 체크 \(metrics.checks) · 콜 \(metrics.calls) · 벳 \(metrics.bets) · 레이즈 \(metrics.raises)",
                                 "Fold \(metrics.folds) · Check \(metrics.checks) · Call \(metrics.calls) · Bet \(metrics.bets) · Raise \(metrics.raises)"))
            metric(language.text("초보자 차트와 비교한 선택 \(metrics.reviewedDecisions)번",
                                 "\(DrillTerms.count(metrics.reviewedDecisions, " choices")) compared with the beginner chart"),
                   language.text("좋음 \(metrics.good) · 괜찮음 \(metrics.fine) · 위험 \(metrics.risky)",
                                 "Good \(metrics.good) · Fine \(metrics.fine) · Risky \(metrics.risky)"))
            note(language.text("앱의 단순한 초보자 차트 기준이에요. 칩 결과와 선택 평가는 서로 달라요.",
                               "Uses the app's simple beginner chart. Chips won and ratings are separate."))
        }
    }

    // MARK: Opening a hand

    private func choose(_ hand: PracticeTableState) {
        if model.freePlayQuestAwaitsAnswer(handID: hand.handID) {
            if model.saveError == nil { reviewChoiceHand = hand }
        } else { openHand(hand) }
    }

    private func openHand(_ hand: PracticeTableState) {
        guard scenePhase == .active, epoch == model.epoch, let review = hand.review else { return }
        let awaiting = model.freePlayQuestAwaitsAnswer(handID: hand.handID)
        if awaiting && model.saveError != nil { return }
        pendingHand = nil
        if model.prepareFreePlayReview(handID: hand.handID, expectedEpoch: epoch) {
            // Only a saved game can be found again after a relaunch; a temporary session
            // for an unarchived hand offers no practice bridge.
            let sessionID = model.state.quickPlaySessions.first { session in
                session.hands.contains { $0.handID == hand.handID } && sessions.contains { $0.id == session.id }
            }?.id
            selectedHand = ArchivedHandSelection(table: hand, review: review, sessionID: sessionID)
        } else if awaiting && model.saveError != nil {
            pendingHand = hand
        }
    }

    // MARK: Words

    private func title(_ text: String) -> some View {
        Text(text).font(GT.title(28)).fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }

    private func note(_ text: String) -> some View {
        Text(text).font(GT.body(15)).foregroundStyle(GT.inkSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func metric(_ name: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(name).font(GT.body(14)).foregroundStyle(GT.inkSecondary)
            Text(value).font(GT.semibold(16)).monospacedDigit()
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func opponentStyles(_ hand: PracticeTableState) -> String {
        hand.computerSeats.map {
            "\(FreeTableWords.seatName($0.seat, language: language)): \($0.style.beginnerTitle(in: language))"
        }
        .joined(separator: "\n")
    }

    /// The place a finished game ended in, or the chips won or lost so far.
    private func outcome(_ session: QuickPlaySession) -> String {
        if let last = session.hands.last, last.isGameOver { return FreeTableWords.standing(last, language: language) }
        return language.text("칩 변화 ", "Chip change ")
            + FreeTableWords.net(session.metrics.netChips, language: language)
    }

    private func status(_ session: QuickPlaySession) -> String {
        let reason = session.endReason ?? session.hands.last.flatMap { hand in
            hand.isGameOver ? (hand.seats[0].stack == 0 ? QuickPlayEndReason.learnerBusted : .completed) : nil
        }
        return switch reason {
        case .completed: language.text("게임 완료", "Game complete")
        case .learnerBusted: language.text("칩을 모두 잃어 끝난 게임", "Ended with no chips left")
        case .endedEarly: language.text("중간에 마친 게임", "Game ended early")
        case nil: language.text("현재 게임", "Current game")
        }
    }
}

private struct ArchivedHandSelection: Identifiable {
    let table: PracticeTableState
    let review: PracticeTableReview
    let sessionID: String?
    var id: String { table.handID }
}

/// Describes this game's saved actions only; tied actions share the same denominator.
enum QuickPlayRecapWords {
    static func headline(folds: Int, checks: Int, calls: Int, bets: Int, raises: Int,
                         language: LearningLanguage) -> String {
        let actions = [("폴드", "fold", folds), ("체크", "check", checks),
                       ("콜", "call", calls), ("벳", "bet", bets), ("레이즈", "raise", raises)]
        let total = actions.reduce(0) { $0 + $1.2 }
        guard let most = actions.map(\.2).max(), most > 0 else {
            return language.text("저장된 핸드에서는 직접 고른 행동이 없어요",
                                 "You made no choices in the saved hands")
        }
        let leaders = actions.filter { $0.2 == most }
        let names = leaders.map { language.text($0.0, $0.1) }
            .joined(separator: language == .korean ? "·" : ", ")
        if leaders.count == 1 {
            return language.text("이 게임의 저장된 핸드에서는 \(KO.object(names)) 가장 많이 골랐어요 · 전체 선택 \(total)번 중 \(most)번",
                                 "You chose to \(names) most often in this game's saved hands · \(most) of \(DrillTerms.count(total, " decisions"))")
        }
        return language.text("이 게임의 저장된 핸드에서는 \(KO.subject(names)) 가장 많았어요 · 각각 전체 선택 \(total)번 중 \(most)번",
                             "Tied for most in this game's saved hands: \(names) · \(most) of \(total) decisions each")
    }
}
