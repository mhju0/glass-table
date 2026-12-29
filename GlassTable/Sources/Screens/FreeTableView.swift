// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import SwiftUI
import UIKit
import GlassTableDrills
import GlassTableEngine

/// The free table: the felt, your turn, and three buttons. Explanations
/// wait in a panel the learner opens only when they want one.
///
/// The model settles every computer action the moment the learner acts. This screen
/// replays those actions one seat at a time, so each move has a moment of its own and
/// the turn visibly comes back before the buttons open.
struct FreeTableView: View {
    @Environment(ProgressionModel.self) private var model
    @Environment(\.learningLanguage) private var language
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.scenePhase) private var scenePhase
    let epoch: UUID
    /// A table that was just dealt replays from the blinds; a reopened one does not.
    var replayFromStart = false
    let onClose: () -> Void
    /// Opens setup while the existing game remains available.
    let onNewTable: () -> Void

    @State private var shownSteps = 0
    @State private var shownHandID = ""
    @State private var thinkingSeat: Int?
    @State private var replay: Task<Void, Never>?
    @State private var replayPlan: FreeTableReplayPlan?
    @State private var replayCursor = FreeTableReplayCursor()
    @State private var replayGeneration = 0
    @State private var previousHand: PracticeTableState?
    @State private var feedback = TableFeedbackCoalescer()
    @State private var feedbackTask: Task<Void, Never>?
    @State private var feedbackPulse: TableFeedbackPulse?
    @State private var lastTurn = ""
    @State private var raising = false
    @State private var raiseAmount = 0
    @State private var hint = PracticeHintPanel()
    /// The win estimate for the decision `winDecision`, worked out once the hint opens.
    @State private var winDecision = ""
    @State private var winShare: Double?
    @State private var winFollowsActions = true
    @State private var winIsSampled = false
    @State private var revealFolded = false
    @State private var confirmEndGame = false
    @State private var showGameReview = false
    @State private var showCoach = false
    @State private var showCoachAfterSheet = false
    @State private var progressSheet: ProgressSheet?
    @State private var reviewChoice: ReviewDestination?
    @State private var pendingReview: (handID: String, destination: ReviewDestination)?
    @State private var failure = false
    @State private var replaySpeed = 1.0
    @State private var lastActionCommit = -Double.infinity
    @State private var handAdvanceLocked = false
    /// D79: the long table offers a place to stop every 20 hands, between hands only.
    @State private var restHandID: String?
    @State private var restDoneHandID: String?
    @State private var countedHands: Set<String> = []
    @State private var handsToReview: [PracticeTableState] = []
    @State private var showHandsToReview = false
    @ScaledMetric(relativeTo: .body) private var resultProseHeight = 110
    /// The hand whose pot breakdown is open in the result dock.
    @State private var openPotsHandID: String?
    @ScaledMetric(relativeTo: .title2) private var raiseAmountHeight = 36
    @ScaledMetric(relativeTo: .body) private var frontTitleMetric = 18
    @ScaledMetric(relativeTo: .body) private var raiseContextHeight = 32
    #if DEBUG
    @State private var demoTable: PracticeTableState?
    @State private var motionStarted = false
    @State private var pausedSnapshot = ""
    @State private var resumedSnapshot = ""
    #endif

    private enum ProgressSheet: Identifiable {
        case quest, review, history, rerun, guide(requestedAt: TimeInterval? = nil), hintWhy

        var id: String {
            switch self {
            case .quest: "quest"
            case .review: "review"
            case .history: "history"
            case .rerun: "rerun"
            case .guide: "guide"
            case .hintWhy: "hintWhy"
            }
        }
    }

    private enum ReviewDestination { case recap, history }

    private var presentationTable: PracticeTableState? {
        #if DEBUG
        if let demoTable { return demoTable }
        #endif
        return model.state.tableState
    }

    private var reduceMotion: Bool {
        #if DEBUG
        if ProcessInfo.processInfo.environment["GT_DEMO_REDUCE_MOTION"] == "1" { return true }
        #endif
        return systemReduceMotion
    }

    var body: some View {
        Group {
            if let table = presentationTable {
                content(table)
            } else {
                FeltBackground(showsMark: false)
            }
        }
        .background(FeltBackground(showsMark: false))
        .overlay(alignment: .topTrailing) {
            #if DEBUG
            if ProcessInfo.processInfo.environment["GT_DEMO_FREE_MOTION_MANUAL"] != nil, !motionStarted {
                Button("Start replay") { motionStarted = true; startReplay() }
                    .buttonStyle(.borderedProminent).accessibilityIdentifier("motion-start")
            }
            #endif
        }
        .onAppear {
            guard let table = model.state.tableState else { return }
            #if DEBUG
            if configureMotion() { return }
            if configureDemoPhase(table) { return }
            #endif
            countSettledHand(table)
            shownHandID = table.handID
            shownSteps = replayFromStart ? 0 : table.replaySteps.count
            resetPlan(table, shown: shownSteps)
            startReplay()
            if !PlayTableGuide.seen, !awaitsQuestAnswer(table) {
                #if DEBUG
                let env = ProcessInfo.processInfo.environment
                if env["GT_DEMO_PRACTICE"] != nil, env["GT_DEMO_PLAY_GUIDE"] == nil { return }
                #endif
                PlayTableGuide.seen = true
                progressSheet = .guide()
            }
        }
        .onDisappear {
            pendingReview = nil
            handAdvanceLocked = false
            stopReplay()
            cancelFeedback()
        }
        .task(id: handAdvanceLocked) {
            guard handAdvanceLocked else { return }
            do { try await Task.sleep(for: .milliseconds(400)) } catch { return }
            handAdvanceLocked = false
        }
        .simultaneousGesture(DragGesture(minimumDistance: 45).onEnded { gesture in
            if gesture.startLocation.x < 24, gesture.translation.width > 80,
               abs(gesture.translation.height) < 60 { closeTable() }
        })
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                startReplay()
                #if DEBUG
                resumedSnapshot = replaySnapshot
                #endif
            } else {
                #if DEBUG
                pausedSnapshot = replaySnapshot
                #endif
                stopReplay(); cancelFeedback()
            }
        }
        .onChange(of: reduceMotion) { _, _ in cancelFeedback(); startReplay() }
        .onChange(of: hint) { _, _ in requestFeedback(.tick) }
        .onChange(of: raiseAmount) { old, new in if old != new, raising { requestFeedback(.tick) } }
        .sensoryFeedback(trigger: feedbackPulse) { _, pulse in
            AppFeedback.hapticsEnabled ? pulse?.kind.sensory : nil
        }
        .onChange(of: feedbackPulse) { _, pulse in
            if let pulse { AppFeedback.table(kind: pulse.kind) }
        }
        .onChange(of: presentationTable?.settlementID) { _, _ in
            if let table = presentationTable { countSettledHand(table) }
        }
        .onChange(of: replayKey) { _, _ in
            guard let table = presentationTable else { return }
            if table.handID != shownHandID {
                pendingReview = nil
                shownHandID = table.handID
                shownSteps = 0
                revealFolded = false
                replaySpeed = 1
                resetPlan(table, shown: 0)
            }
            startReplay()
        }
        .onChange(of: model.epoch) { _, _ in closeTable() }
        .onChange(of: model.saveError != nil) { _, failed in
            guard !failed, let pendingReview else { return }
            openReview(pendingReview.destination, handID: pendingReview.handID)
        }
        .sheet(item: $progressSheet, onDismiss: {
            if showCoachAfterSheet {
                showCoachAfterSheet = false
                showCoach = true
            }
        }) { sheet in
            if let table = presentationTable {
                switch sheet {
                case .quest:
                    FreePlayQuestSheet(
                        question: FreePlayQuestQuestion(table),
                        onJoin: { _ = model.joinFreePlayQuest(handID: table.handID, expectedEpoch: epoch) },
                        onAnswer: { _ = model.resolveFreePlayQuest($0, handID: table.handID, expectedEpoch: epoch) },
                        onClose: { progressSheet = nil })
                case .review:
                    if let review = table.review {
                        FreePlayReviewSheet(
                            table: table, review: review, onNext: table.isGameOver ? nil : {
                                progressSheet = nil
                                continueAfterHand(table)
                            }, onDetail: {
                                showCoachAfterSheet = true
                                progressSheet = nil
                            }, onClose: { progressSheet = nil })
                        .presentationContentInteraction(.scrolls)
                    }
                case .history:
                    FreeTableInfoSheet(content: .history, table: table, shownSteps: shownCount(table),
                                       revealFolded: $revealFolded) { progressSheet = nil }
                case .rerun:
                    if let spot = table.review.flatMap(HandRerunSpot.init) {
                        HandRerunView(spot: spot, table: table) { progressSheet = nil }
                    }
                case .hintWhy:
                    if let live = liveHint(table) {
                        FreeHintExplanation(hint: live, board: table.visibleBoard.compactMap(Card.init),
                                            hole: table.learnerHole.compactMap(Card.init)) { progressSheet = nil }
                        .presentationDragIndicator(.visible)
                    }
                case .guide(let requestedAt):
                    FreeTableInfoSheet(content: .guide, table: table, shownSteps: shownCount(table),
                                       revealFolded: $revealFolded, guideRequestedAt: requestedAt) { progressSheet = nil }
                }
            }
        }
        .fullScreenCover(isPresented: $showCoach) {
            if let table = presentationTable {
                let session = model.state.quickPlaySessions.first { $0.hands.contains(table) }
                FreeTableHandCoachView(table: table, sessionID: session?.id) { showCoach = false }
            }
        }
        .fullScreenCover(isPresented: $showGameReview) {
            QuickPlayArchiveView(sessions: currentReviewSessions, epoch: epoch) { showGameReview = false }
        }
        .fullScreenCover(isPresented: $showHandsToReview) {
            QuickPlayArchiveView(sessions: [], hands: handsToReview, epoch: epoch) { showHandsToReview = false }
        }
        .confirmationDialog(language.text("게임을 마칠까요?", "End this game?"),
                            isPresented: $confirmEndGame, titleVisibility: .visible) {
            Button(language.text("게임 마치기", "End game"), role: .destructive) {
                guard let table = model.state.tableState,
                      model.endTable(handID: table.handID, expectedEpoch: epoch) else { return }
                onClose()
            }
            Button(language.text("계속하기", "Keep playing"), role: .cancel) {}
        } message: { Text(endGameMessage) }
        .modifier(FreePlayQuestReviewNotice(isPresented: Binding(
            get: { reviewChoice != nil },
            set: { if !$0 { reviewChoice = nil } }
        ), onQuest: {
            if let table = presentationTable { openQuest(table) }
        }, onReview: {
            guard let destination = reviewChoice, let table = presentationTable else { return }
            openReview(destination, handID: table.handID)
        }))
        .alert(language.text("선택을 처리하지 못했어요", "Couldn't apply that choice"), isPresented: $failure) {
            Button(language.text("확인", "OK"), role: .cancel) {}
        } message: {
            Text(language.text("저장된 테이블은 그대로예요. 현재 차례와 가능한 선택을 다시 확인해 주세요.",
                               "Your saved table is unchanged. Check the current turn and available choices."))
        }
        .modifier(ProgressSaveNotice())
    }

    private var currentReviewSessions: [QuickPlaySession] {
        if let table = presentationTable, table.isGameOver, model.state.tableState?.handID == table.handID,
           let finished = model.state.finishedQuickPlaySession {
            return [finished]
        }
        let saved = model.state.quickPlaySessions.filter { session in
            !session.hands.isEmpty && (session.id == model.state.activeQuickPlaySessionID
                || presentationTable.map { session.hands.last?.handID == $0.handID } == true)
        }
        if !saved.isEmpty { return saved }
        guard let table = presentationTable, table.handLimit != nil, table.review != nil else { return [] }
        // A pre-archive game can still review its current settled hand before the next save.
        var legacy = QuickPlaySession(table: table)
        legacy.capture(table)
        return [legacy]
    }

    private var endGameMessage: String {
        if presentationTable?.street == .finished {
            return language.text("끝난 빠른 게임 핸드는 기록에 남아요.", "Past quick game hands stay in History.")
        }
        return language.text("진행 중인 핸드는 버리고, 끝난 빠른 게임 핸드는 기록에 남아요. 닫으면 게임이 잠시 멈추고, 나중에 이어 할 수 있어요.",
                             "The unfinished hand is discarded. Past quick game hands stay in History. Close pauses the game so you can resume.")
    }

    private var replayKey: String {
        guard let table = presentationTable else { return "" }
        return "\(table.handID)-\(table.replaySteps.count)"
    }

    private func isReplaying(_ table: PracticeTableState) -> Bool {
        table.handID != shownHandID || shownSteps < table.replaySteps.count
            || (replayPlan?.table.handID == table.handID && replayCursor.elapsed < (replayPlan?.duration ?? 0))
            || (table.review != nil && visualProjection(table)?.frame.settled == false)
    }

    // MARK: Layout

    @ViewBuilder
    private func content(_ table: PracticeTableState) -> some View {
        GeometryReader { geometry in
            let availableHeight = geometry.size.height
            let hintIsOpen = hint.face(at: PracticeHintPanel.decision(table)) != .closed
            let limit = availableHeight * 0.62 - 40
            let canPinActions = !raising && !isReplaying(table) && table.review == nil && table.currentSeat == 0
            // AX5 needs room for the full price and pot line above the pinned actions.
            let factsClearance: CGFloat = !hintIsOpen && typeSize == .accessibility5 ? 44 : 0
            let actionLimit = min(availableHeight - 48, max(hintIsOpen ? 480 : 410, limit) + factsClearance)
            let dockLimit: CGFloat? = typeSize.isAccessibilitySize
                ? max(0, canPinActions ? actionLimit : limit)
                : hintIsOpen || showsResult(table) ? max(0, availableHeight - 160) : nil
            Group {
                if typeSize.isAccessibilitySize {
                    scrollableTable(table)
                } else if hintIsOpen || table.review != nil || GT.shortScreen {
                    ViewThatFits(in: .vertical) {
                        tableSurface(table, fillsHeight: true)
                            .padding(.horizontal, 8).padding(.bottom, 12)
                        // An iPhone SE has no spare height, so a warning in the panel costs the
                        // table its last-action line, and Raise or a hint makes it scroll.
                        if GT.shortScreen {
                            tableSurface(table, fillsHeight: true, showsLastAction: false)
                                .padding(.horizontal, 8).padding(.bottom, 12)
                        }
                        scrollableTable(table)
                    }
                } else {
                    tableSurface(table, fillsHeight: true)
                        .padding(.horizontal, 8).padding(.bottom, 12)
                        .frame(maxHeight: .infinity, alignment: .top)
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                stableDock(table, heightLimit: dockLimit)
            }
        }
        .gtChrome(leading: {
            HStack(alignment: typeSize.isAccessibilitySize ? .top : .center, spacing: 10) {
                ChromeButton.close(closeTable)
                GTActionCaption(text: title(table), weight: .semibold, baseSize: 15, ink: GT.onFeltSecondary,
                                identifier: "free-table-title")
                    .fixedSize(horizontal: false, vertical: true)
                    .gtTablePartTextCap()
            }
        }, trailing: {
            Menu {
                Button(language.text("퀘스트", "Quest")) { openQuest(table) }
                    .disabled(isReplaying(table) || model.saveError != nil)
                    .accessibilityIdentifier("free-menu-quest")
                Button(language.text("핸드 기록", "Hand history")) { requestReview(.history, table: table) }
                    .accessibilityIdentifier("free-menu-history")
                Button(language.text("테이블 안내", "Table guide")) {
                    #if DEBUG
                    if ProcessInfo.processInfo.environment["GT_TEST_FREE_GUIDE_TIMING"] == "1" {
                        progressSheet = .guide(requestedAt: ProcessInfo.processInfo.systemUptime)
                        return
                    }
                    #endif
                    progressSheet = .guide()
                }
                .accessibilityIdentifier("free-menu-guide")
                Divider()
                Button(language.text("게임 마치기", "End game"), role: .destructive) { confirmEndGame = true }
                Button(language.text("새 테이블 만들기", "Set up a new table"), action: onNewTable)
                    .disabled(model.saveError != nil)
                if !currentReviewSessions.isEmpty {
                    Button(language.text("게임 돌아보기", "Game review")) {
                        openGameArchive()
                    }
                }
            } label: {
                ChromeGlyph(symbol: "ellipsis", role: .navigation)
            }
            .accessibilityLabel(language.text("게임 메뉴", "Game menu"))
            .accessibilityIdentifier("free-game-menu")
        })
    }

    private func scrollableTable(_ table: PracticeTableState) -> some View {
        ScrollView {
            tableSurface(table).padding(.horizontal, 8).padding(.bottom, 12)
        }
        .scrollBounceBehavior(.basedOnSize)
        // On a small phone an open hint leaves room for part of the table. Start with the part
        // the choice needs: the shared cards, the pot and the learner's own cards.
        .defaultScrollAnchor(typeSize.isAccessibilitySize ? nil : .bottom)
        .accessibilityIdentifier("free-table-scroll")
        // Ends at the panel instead of running under it, so a growing panel resizes the scroll
        // view and the anchor keeps the learner's cards in sight.
        .padding(.bottom, typeSize.isAccessibilitySize ? 0 : 1)
    }

    private func openQuest(_ table: PracticeTableState) {
        guard presentationTable?.handID == table.handID, !isReplaying(table),
              model.saveError == nil else { return }
        progressSheet = .quest
    }

    private func title(_ table: PracticeTableState) -> String {
        let remaining = table.remainingPlayers(settled: !isReplaying(table) && table.street == .finished)
        let players = switch remaining {
        case 1: language.text("한 명 남음", "1 player left")
        case let count where count < table.seatCount:
            language.text("\(count)명 남음", "\(count) players left")
        case 2: language.text("두 명", "Two players")
        case 3: language.text("세 명", "Three players")
        default: language.text("네 명", "Four players")
        }
        if let limit = table.handLimit {
            return language.text("\(players) · 핸드 \(table.handNumber + 1)/\(limit)",
                                 "\(players) · Hand \(table.handNumber + 1) of \(limit)")
        }
        return language.text("\(players) · \(table.handNumber + 1)번째 핸드",
                             "\(players) · Hand \(table.handNumber + 1)")
    }

    // MARK: Table

    private func tableSurface(_ table: PracticeTableState, fillsHeight: Bool = false,
                              showsLastAction: Bool = true) -> some View {
        let projection = visualProjection(table)
        let visuals = projection?.visuals.withholdingWinnerEmphasis(awaitsQuestAnswer(table))
        let frame = projection?.frame ?? table.frame(after: shownCount(table))
        let board = projection?.visibleBoard ?? Array((table.review?.board ?? table.visibleBoard).prefix(frame.boardCount))
        let pot = projection?.pot ?? frame.pot
        let pots = table.review?.displayedPots ?? []
        let award = frame.settled ? nil : projection?.potIndex
        let sidePotText = pots.count < 2 || pot == 0 ? nil : award.map { index in
            let remaining = projection!.remainingPots[index]
            let name = index == 0 ? language.text("메인 팟 · \(remaining)칩", "Main pot · \(remaining)")
                : language.text("사이드 팟 \(index) · \(remaining)칩", "Side pot \(index) · \(remaining)")
            return name + language.text("\n전체 \(pot)칩", "\nTotal \(pot)")
        }
        // The chips leave for the winner. The label keeps the size of the pot they came from.
        let isPaid = award != nil || (frame.settled && !pots.isEmpty)
        let shownPot = isPaid ? pots.reduce(0) { $0 + $1.amount } : pot
        let potText = sidePotText ?? language.text("팟 \(shownPot)칩", "Pot \(shownPot)")
        let potSpoken = sidePotText ?? language.text("팟 \(shownPot)칩", "Pot, \(DrillTerms.count(shownPot, " chips"))")
        let betweenHands: Bool = projection?.isBetweenHands ?? false
        return TableSurface(
            seats: (0..<table.seatCount).map { seat($0, table: table, frame: frame) },
            center: TableCenter(board: board.compactMap(Card.init), reservesBoard: true,
                                potTotal: potText, potSpoken: potSpoken,
                                lastAction: frame.settled ? nil : latestAction(table),
                                isSettled: frame.settled && showsResult(table),
                                isPaidOut: frame.settled || betweenHands),
            freeVisuals: visuals,
            freeReduceMotion: reduceMotion,
            freeHoles: (projection?.transitioning == true ? projection!.visibleHole : table.review?.holeCards ?? [table.learnerHole]).map(\.highCardFirst),
            freeBoard: projection?.transitioning == true ? projection!.visibleBoard : table.review?.board ?? table.visibleBoard,
            fillsHeight: fillsHeight,
            isFreeTable: true,
            showsLastAction: showsLastAction)
            .accessibilityIdentifier("practice-table")
            .accessibilityValue(replayDebugValue(visuals))
    }

    private func shownCount(_ table: PracticeTableState) -> Int {
        table.handID == shownHandID ? min(shownSteps, table.replaySteps.count) : 0
    }

    /// Clockwise from the learner at the bottom right.
    private func seat(_ seat: Int, table: PracticeTableState, frame: PracticeTableFrame) -> TableSeat {
        let projection = visualProjection(table)
        let places: [TableSeat.Place] = switch table.seatCount {
        case 2: [.bottomTrailing, .topLeading]
        case 3: [.bottomTrailing, .topLeading, .topTrailing]
        default: [.bottomTrailing, .bottomLeading, .topLeading, .topTrailing]
        }
        let review = frame.settled ? table.review : nil
        let out = table.isOut(seat, settled: frame.settled)
        let alreadyOut = table.isOut(seat, settled: false)
        let hand: TableSeat.Hand
        if alreadyOut {
            hand = .none
        } else if let projection, !projection.visuals.exposed.contains(seat), !(frame.settled && revealFolded) {
            hand = .faceDown
        } else if let projection, projection.visuals.exposed.contains(seat) {
            hand = .faceUp(projection.visibleHole[seat].highCardFirst.compactMap(Card.init))
        } else if seat == 0 {
            hand = .faceUp(table.learnerHole.highCardFirst.compactMap(Card.init))
        } else if let review, revealFolded || (Self.wentToShowdown(review) && !frame.folded[seat]) {
            hand = .faceUp(review.holeCards[seat].highCardFirst.compactMap(Card.init))
        } else {
            hand = .faceDown
        }
        let won = review?.pots.contains { $0.winners.contains(seat) } == true
        let style = table.computerSeats.first(where: { $0.seat == seat })?.style
        let hidden = seat > 0 && table.isStyleHidden(seat: seat)
        let status: String?
        if out {
            let result = alreadyOut ? nil : review.flatMap { seatResult(seat, table: table, review: $0) }
            status = [result, language.text("탈락", "Out")].compactMap { $0 }.joined(separator: " · ")
        } else if projection?.oddAward.contains(seat) == true {
            status = "+1"
        } else if let amount = projection?.refilling[seat] {
            status = language.text("+\(amount) 채움", "+\(amount) refill")
        } else if let amount = projection?.returned[seat], frame.settled == false {
            status = language.text("반환 \(amount)", "Returned \(amount)")
        } else if let amount = projection?.credits[seat], frame.settled == false {
            status = "+\(amount)"
        } else if won, let review {
            // The seat shows the hand's net, the same number as the result headline.
            // A payout includes the winner's own chips, so it read as a second total.
            let net = review.endingStacks[seat] - review.startingStacks[seat]
            let amount = net > 0 ? "+\(net)" : net < 0 ? "−\(-net)" : "±0"
            status = [seatResult(seat, table: table, review: review), amount].compactMap { $0 }.joined(separator: " ")
        } else if let review, let result = seatResult(seat, table: table, review: review) {
            status = result
        } else if thinkingSeat == seat {
            status = language.text("생각 중…", "Thinking…")
        } else if frame.stacks[seat] == 0, !frame.folded[seat], projection?.isBetweenHands != true {
            let amount = replayPlan?.allInAmount(seat: seat, after: shownCount(table)) ?? frame.streetCommitted[seat]
            status = amount > 0 ? language.text("올인 \(amount)", "All in \(amount)") : language.text("올인", "All in")
        } else if frame.folded[seat] {
            // For the rest of the hand, or the next street would show the style of a seat still in.
            status = language.text("폴드", "Folded")
        } else if let event = frame.lastEvent[seat], event.action != nil {
            if frame.stacks[seat] == 0, event.chips > 0 {
                status = language.text("올인 \(frame.streetCommitted[seat])", "All in \(frame.streetCommitted[seat])")
            } else if event.label == "raise" {
                status = language.text("\(frame.streetCommitted[seat])까지 레이즈", "Raise to \(frame.streetCommitted[seat])")
            } else if event.label == "bet" {
                status = language.text("벳 \(event.chips)", "Bet \(event.chips)")
            } else if event.label == "check" {
                status = language.text("체크", "Check")
            } else if event.label == "call" {
                status = language.text("콜 \(event.chips)", "Call \(event.chips)")
            } else {
                status = eventDescription(event)
            }
        } else if let event = frame.lastEvent[seat], event.chips > 0, !frame.settled {
            // A posted blind is the chip marker beside the seat. Unnamed, it was a dot
            // and a number with no reason to be there.
            status = language.text("블라인드 \(event.chips)칩", "Blind \(event.chips)")
        } else {
            status = table.hidesStyles ? nil : style?.beginnerTitle(in: language)
        }
        let myTurn = seat == 0 && !isReplaying(table) && table.currentSeat == 0
        return TableSeat(
            id: "practice-\(seat)",
            place: places[seat],
            name: seatName(seat),
            status: myTurn && frame.lastEvent[seat]?.action != nil ? nil : status,
            tone: thinkingSeat == seat || won ? .action : .neutral,
            isActive: thinkingSeat == seat || myTurn,
            isFolded: frame.folded[seat],
            isDealer: table.dealer == seat && projection?.visuals.dealerMoving != true,
            hand: hand,
            stack: out ? nil : frame.stacks[seat],
            // Paid out, the bets are in the winner's stack.
            committed: frame.settled ? nil : frame.streetCommitted[seat],
            isHero: seat == 0,
            styleHidden: hidden,
            revealedStyle: table.hidesStyles && !hidden ? style?.beginnerTitle(in: language) : nil,
            onReveal: hidden ? { _ = model.revealTableStyle(seat: seat, handID: table.handID, expectedEpoch: epoch) } : nil)
    }

    /// D85: at table sizes a settled hand is told on the felt. Each seat names its own hand
    /// beside its cards and the dock's header carries the chips, so the dock stays short
    /// enough to leave the whole table in view. Accessibility sizes keep the dock's list,
    /// because there the dock covers most of the table.
    private func showsResult(_ table: PracticeTableState) -> Bool {
        !typeSize.isAccessibilitySize && table.review != nil && !isReplaying(table)
    }

    /// How this seat finished: the hand it showed, or a fold.
    private func seatResult(_ seat: Int, table: PracticeTableState, review: PracticeTableReview) -> String? {
        guard !typeSize.isAccessibilitySize else { return nil }
        if table.seats[seat].folded { return language.text("폴드", "Folded") }
        // A quest may still ask the learner to name this hand.
        return awaitsQuestAnswer(table) ? nil : showdownRank(seat, review: review, table: table)
    }

    /// "방금: 토마스 콜 2칩": the newest action already shown, by anyone.
    private func latestAction(_ table: PracticeTableState) -> String? {
        for step in table.replaySteps.prefix(shownCount(table)).reversed() {
            guard case let .action(index) = step else { continue }
            let event = table.events[index]
            guard let action = event.action else { continue }
            let name = seatName(event.seat)
            let what = switch action {
            case .fold: language.text("폴드", "folded")
            case .check: language.text("체크", "checked")
            case .call: language.text("콜 \(event.chips)칩", "called \(event.chips)")
            case .raise where event.label == "bet":
                language.text("벳 \(event.chips)칩", "bet \(event.chips)")
            case .raise(let total):
                language.text("\(total)칩까지 레이즈", "raised to \(total)")
            }
            return language.text("방금: \(name) \(what)", "Just now: \(event.seat == 0 ? "you" : name) \(what)")
        }
        return nil
    }

    private func previousAction(in table: PracticeTableState) -> String? {
        for step in table.replaySteps.prefix(shownCount(table)).reversed() {
            guard case let .action(index) = step else { continue }
            let event = table.events[index]
            guard event.seat == 0, event.action != nil else { continue }
            let action = eventDescription(event)
            return language.text("내 이전 행동 · \(action)", "Your last action · \(action)")
        }
        return nil
    }

    static func wentToShowdown(_ review: PracticeTableReview) -> Bool {
        review.pots.contains { $0.eligibleSeats.count > 1 }
    }

    // MARK: Controls

    private func stableDock(_ table: PracticeTableState, heightLimit: CGFloat?) -> some View {
        ActionSheet {
            GTStableDockLayout(heightLimit: heightLimit) {
                GeometryReader { geometry in
                    // Keep all three actions below the scrolling header on both live faces.
                    if heightLimit != nil, !raising, !isReplaying(table),
                       table.review == nil, table.currentSeat == 0 {
                        ViewThatFits(in: .vertical) {
                            controls(table, minimumHeight: 0, scrollsHeader: true)
                                .frame(maxHeight: .infinity)
                            scrollingDockFace(table, height: geometry.size.height)
                        }
                    } else if heightLimit != nil {
                        scrollingDockFace(table, height: geometry.size.height)
                    } else {
                        dockFace(table, minimumHeight: geometry.size.height)
                    }
                }
                dockSizingTemplates(table)
                    .hidden().accessibilityHidden(true).allowsHitTesting(false)
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("free-dock-faces")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("free-dock")
        // Here, not on `controls`, which the hidden sizing probe draws a second time.
        .task(id: winRequest(table)) { await estimateWin(table) }
    }

    private func dockFace(_ table: PracticeTableState, minimumHeight: CGFloat) -> some View {
        controls(table, minimumHeight: minimumHeight)
    }

    private func scrollingDockFace(_ table: PracticeTableState, height: CGFloat) -> some View {
        ScrollView { dockFace(table, minimumHeight: height) }
            .flashesScrollBar(when: raising)
            .showsRaisedEdge()
            .scrollBounceBehavior(.basedOnSize)
            .accessibilityIdentifier("free-dock-content")
    }

    private func hintCard(_ live: PracticeHint, at decision: String) -> some View {
        FreeHintCard(hint: live, expanded: hint.face(at: decision) == .why,
                     onWhy: {
                         if typeSize.isAccessibilitySize { progressSheet = .hintWhy }
                         else { withDockMotion { hint.toggleWhy() } }
                     },
                     onClose: { withDockMotion { hint.dismiss() } })
    }

    /// The dock fits the face it shows, so no band is left between the turn row and the
    /// buttons. Turns and a plain result share one height (yours, with the Hint button), so
    /// the table holds still from the deal to the last chip; a warning, the hint, Raise or a
    /// result with more to say makes it taller, growing up from the buttons. Sizing never
    /// reads future cards.
    @ViewBuilder
    private func dockSizingTemplates(_ table: PracticeTableState) -> some View {
        let settled = !isReplaying(table) && table.review != nil
        if settled {
            // This body scrolls, so it has no natural height to measure live.
            VStack(alignment: .leading, spacing: headerGap(table)) {
                statusRow(table)
                if restHandID == table.handID { restCard(table) }
                else if let review = table.review { result(review, table: table) }
            }
        } else {
            controls(table, minimumHeight: 0)
        }
        if !settled || !typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 12) {
                turnHeader(warning: nil, price: 14, pot: 100, onHint: {})
                actionSlots(owed: 14, price: 14, allIn: true, bet: false,
                            foldEnabled: false, middleEnabled: false, raiseEnabled: false,
                            reason: "", onFold: {}, onMiddle: {}, onRaise: {})
                if hintBelowActions { hintButton(fullWidth: true, action: {}) }
            }
        }
    }

    /// The result opens with a row of links and the rest card with a line of text. The header
    /// above them already has its own room.
    private func headerGap(_ table: PracticeTableState) -> CGFloat {
        showsResult(table) ? 0 : 12
    }

    /// Whether the learner has folded and is watching the others finish.
    private func canSkip(_ table: PracticeTableState) -> Bool {
        isReplaying(table) && table.frame(after: shownCount(table)).folded[0]
    }

    private var skipLink: some View {
        Button(language.text("결과로 넘기기", "Skip to result")) {
            replaySpeed = 3
            startReplay()
        }
        .buttonStyle(GTOutlinedAction()).accessibilityIdentifier("free-skip-result")
        .disabled(replaySpeed == 3)
    }

    @ViewBuilder
    private func dockHeading(_ table: PracticeTableState) -> some View {
        if raising && !isReplaying(table), table.review == nil {
            raiseHeader(FreeRaisePresentation(table: table), amount: raiseAmount,
                        onCancel: { withDockMotion { raising = false } })
        } else if !isReplaying(table), table.review == nil, table.currentSeat == 0 {
            let decision = PracticeHintPanel.decision(table)
            if let live = liveHint(table), hint.face(at: decision) != .closed {
                hintCard(live, at: decision).transition(.opacity)
            } else {
                let frame = table.frame(after: shownCount(table))
                turnHeader(warning: warning(table), price: FreeDockChoices(frame: frame).price, pot: frame.pot,
                           previousAction: previousAction(in: table),
                           onHint: liveHint(table) == nil ? nil : { withDockMotion { hint.show(at: decision) } })
            }
        } else {
            statusRow(table)
        }
    }

    private func controls(_ table: PracticeTableState, minimumHeight: CGFloat,
                          scrollsHeader: Bool = false) -> some View {
        GTAnchoredDockFaceLayout(minimumHeight: minimumHeight, gap: headerGap(table),
                                 scrollsBody: !isReplaying(table) && table.review != nil,
                                 scrollsHeader: scrollsHeader) {
            if scrollsHeader {
                let hintIsOpen = hint.face(at: PracticeHintPanel.decision(table)) != .closed
                ScrollView { dockHeading(table) }
                    .flashesScrollBar(when: hintIsOpen)
                    .id(hintIsOpen)
                    .scrollBounceBehavior(.basedOnSize)
                    .accessibilityIdentifier(hintIsOpen ? "free-hint-content" : "free-turn-content")
            } else {
                dockHeading(table)
            }
            Group {
            if isReplaying(table) {
                VStack(alignment: .leading, spacing: 12) {
                    actionRow(table, enabled: false)
                    if typeSize.isAccessibilitySize, canSkip(table) { skipLink }
                }
            } else if table.review != nil, restHandID == table.handID {
                ScrollView { restCard(table).frame(maxWidth: .infinity, alignment: .leading) }
                    .flashesScrollBar(when: typeSize.isAccessibilitySize)
                    .showsRaisedEdge()
                    .accessibilityIdentifier("free-rest-body")
            } else if let review = table.review {
                ScrollView { result(review, table: table).frame(maxWidth: .infinity, alignment: .leading) }
                    .flashesScrollBar(when: typeSize.isAccessibilitySize)
                    .showsRaisedEdge()
                    .accessibilityIdentifier("free-result-body")
            } else if raising {
                raisePanel(table)
            } else {
                actionRow(table, enabled: table.currentSeat == 0)
            }
            }
        }
        .disabled(model.saveError != nil)
        .animation(reduceMotion ? nil : GT.Motion.change, value: raising)
        .animation(reduceMotion ? nil : GT.Motion.fade, value: hint)
        .animation(reduceMotion ? nil : GT.Motion.change, value: isReplaying(table))
    }

    /// The open hint's decision while its win estimate is still missing.
    private func winRequest(_ table: PracticeTableState) -> String? {
        let decision = PracticeHintPanel.decision(table)
        guard hint.face(at: decision) != .closed, winDecision != decision,
              let live = liveHint(table), live.toCall > 0, !live.hasContestedSidePot else { return nil }
        return decision
    }

    /// Reads each opponent's range off the main actor.
    private func estimateWin(_ table: PracticeTableState) async {
        guard let decision = winRequest(table) else { return }
        let worker = Task.detached(priority: .userInitiated) {
            PracticeWinChance(table: table, isCancelled: { Task.isCancelled })
        }
        let chance = await withTaskCancellationHandler(operation: { await worker.value }, onCancel: { worker.cancel() })
        // Keep it only for the decision still on screen.
        guard !Task.isCancelled, let shown = presentationTable,
              PracticeHintPanel.decision(shown) == decision else { return }
        withDockMotion {
            winDecision = decision
            winShare = chance?.share
            winFollowsActions = chance?.followsActions ?? true
            winIsSampled = if case .some(.sampled(_)) = chance?.method { true } else { false }
        }
    }

    private func dockTitle(_ table: PracticeTableState) -> String {
        if let thinkingSeat {
            return language.text("\(seatName(thinkingSeat)) 차례", "\(seatName(thinkingSeat))'s turn")
        }
        if isReplaying(table) {
            let frame = table.frame(after: shownCount(table))
            let live = frame.folded.indices.filter { !frame.folded[$0] }
            let funded = live.filter { frame.stacks[$0] > 0 }
            let shownBet = frame.streetWager
            let runningOut = live.count > 1 && funded.count <= 1
                && funded.allSatisfy { frame.streetCommitted[$0] >= shownBet }
            return runningOut ? language.text("끝까지 펼쳐요", "Running it out")
                : language.text("카드를 나눠요", "Dealing")
        }
        guard let review = table.review else { return language.text("선택할 차례", "Your turn") }
        if restHandID == table.handID { return language.text("여기서 쉬어 가도 좋아요", "A good place to stop") }
        return resultHeadline(review, table: table)
    }

    private func warning(_ table: PracticeTableState) -> String? {
        guard !isReplaying(table), table.review == nil, table.currentSeat == 0,
              table.legalActions.contains(.call) else { return nil }
        if table.amountToCall >= table.seats[0].stack {
            return language.text("남은 칩 전부로 콜해요", "Calling puts you all in")
        }
        if table.raiseBlock == .shortAllInDidNotReopen {
            return language.text("올인이 작아서 다시 올릴 수 없어요", "Their all-in was short, so no re-raise")
        }
        return nil
    }

    /// Who is acting, or how the hand ended. What stands beside it takes the Hint button's
    /// place, so the dock keeps its height after a fold and at the result.
    private func statusRow(_ table: PracticeTableState) -> some View {
        let resting = restHandID == table.handID && !isReplaying(table)
        let skips = canSkip(table) && !typeSize.isAccessibilitySize
        let title = dockTitle(table)
        func row(_ shown: String) -> some View {
            HStack(alignment: skips ? .center : .firstTextBaseline, spacing: 12) {
                Text(shown).font(GT.title(18)).foregroundStyle(GT.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel(title)
                    .accessibilityAddTraits(resting ? .isHeader : [])
                    .accessibilityIdentifier(resting ? "free-rest-title" : "free-table-status")
                if skips {
                    Spacer(minLength: 0)
                    skipLink.fixedSize()
                } else if showsResult(table), !resting, let review = table.review {
                    Spacer(minLength: 0)
                    netLabel(netChips(review)).fixedSize()
                }
            }
        }
        // The header keeps one line, so a long headline gives way to the bare result.
        return ViewThatFits(in: .horizontal) {
            row(title)
            row(typeSize.isAccessibilitySize ? title : shortTitle(table) ?? title)
        }
        .frame(minHeight: 44, alignment: .leading)
    }

    private func netChips(_ review: PracticeTableReview) -> Int {
        review.endingStacks[0] - review.startingStacks[0]
    }

    private func netLabel(_ net: Int) -> some View {
        Text(FreeTableWords.net(net, language: language)).font(GT.semibold(15).monospacedDigit())
            .foregroundStyle(net > 0 ? GT.cta : GT.inkSecondary)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("free-table-net")
    }

    /// The hint for the decision on screen, from public facts only. Nil while the learner's
    /// cards are still being dealt or nothing is theirs to decide.
    private func liveHint(_ table: PracticeTableState) -> PracticeHint? {
        guard !isReplaying(table), table.review == nil, table.currentSeat == 0,
              visualProjection(table)?.heroExposed ?? true,
              let hint = PracticeHint(table: table) else { return nil }
        guard winDecision == PracticeHintPanel.decision(table) else { return hint }
        return hint.with(winShare: winShare, followsActions: winFollowsActions, sampled: winIsSampled)
    }

    /// "Your turn" and the Hint button. The table shows the pot and the Call button its
    /// price, so the header repeats neither (D85). At accessibility sizes the table can be
    /// scrolled out of sight, and the header keeps both.
    private func turnHeader(warning: String?, price: Int, pot: Int, previousAction: String? = nil,
                            onHint: (() -> Void)?) -> some View {
        let facts = price == 0
            ? language.text("콜할 칩 없음 · 팟 \(pot)칩", "Nothing to call · Pot \(pot)")
            : language.text("콜 \(price)칩 · 팟 \(pot)칩", "Call \(price) · Pot \(pot)")
        let spokenFacts = price == 0
            ? language.text("콜할 칩 없음, 팟 \(pot)칩", "Nothing to call, pot \(DrillTerms.count(pot, " chips"))")
            : language.text("콜하려면 \(price)칩, 팟 \(pot)칩",
                            "To call \(DrillTerms.count(price, " chips")), pot \(DrillTerms.count(pot, " chips"))")
        // Beside the button a large title is left one letter wide, so it goes above.
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 8))
        return VStack(alignment: .leading, spacing: 6) {
            layout {
                VStack(alignment: .leading, spacing: 2) {
                    Text(language.text("선택할 차례", "Your turn")).font(GT.title(18)).foregroundStyle(GT.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityValue(typeSize.isAccessibilitySize ? "" : spokenFacts)
                        .accessibilityIdentifier("free-table-status")
                    if typeSize.isAccessibilitySize {
                        Text(facts).font(GT.body(14).monospacedDigit()).foregroundStyle(GT.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .gtTablePartTextCap()
                            .accessibilityLabel(spokenFacts)
                            .accessibilityIdentifier("free-turn-facts")
                    }
                    if let previousAction {
                        Text(previousAction).font(GT.body(14)).foregroundStyle(GT.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("free-previous-action")
                    }
                }
                if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
                if let onHint, !hintBelowActions { hintButton(action: onHint) }
            }
            if let warning {
                Text(warning).font(GT.body(13)).foregroundStyle(GT.cta)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func actionRow(_ table: PracticeTableState, enabled: Bool) -> some View {
        let frame = table.frame(after: shownCount(table))
        let choices = FreeDockChoices(frame: frame)
        let owed = choices.owed
        let price = choices.price
        let allIn = choices.allIn
        let bet = choices.bet
        let actions = table.legalActions
        let minimumRaise = actions.compactMap { action -> Int? in
            if case let .raise(to: amount) = action { return amount }; return nil
        }.first
        let reason: String
        if model.saveError != nil {
            reason = language.text("저장 문제를 해결한 뒤 선택해 주세요", "Resolve the save problem before choosing")
        } else if frame.folded[0] {
            reason = language.text("이미 폴드했어요", "You have folded")
        } else if isReplaying(table) {
            reason = thinkingSeat.map { language.text("\(seatName($0)) 차례예요", "\(seatName($0)) is taking their turn") }
                ?? language.text("카드를 나누는 동안 기다려 주세요", "Wait while the cards are dealt")
        } else {
            reason = language.text("현재 차례에 선택할 수 없어요", "Unavailable on this turn")
        }
        let raiseReason: String
        switch enabled && model.saveError == nil ? table.raiseBlock : nil {
        case .noChipsBeyondCall:
            raiseReason = language.text("콜 뒤에 더 낼 칩이 없어요", "You have no chips beyond the call")
        case .noOpponentCanAnswer:
            raiseReason = language.text("콜할 칩이 남은 상대가 없어요", "No opponent has chips left to call")
        case .shortAllInDidNotReopen:
            raiseReason = language.text("올인이 작아서 다시 올릴 수 없어요", "The all-in was short, so no re-raise")
        case nil:
            raiseReason = reason
        }
        let canAct = enabled && model.saveError == nil
        let suggested: GTActionRole? = canAct && hint.face(at: PracticeHintPanel.decision(table)) != .closed
            ? liveHint(table).map { Self.role(of: $0.verdict) } : nil
        let decision = PracticeHintPanel.decision(table)
        let belowHint: (() -> Void)? = hintBelowActions && hint.face(at: decision) == .closed
            && liveHint(table) != nil ? { withDockMotion { hint.show(at: decision) } } : nil
        return VStack(spacing: 8) {
            actionSlots(owed: owed, price: price, allIn: allIn, bet: bet,
                           foldEnabled: canAct && actions.contains(.fold),
                           middleEnabled: canAct && actions.contains(owed == 0 ? .check : .call),
                           raiseEnabled: canAct && minimumRaise != nil,
                           reason: reason, raiseReason: raiseReason, suggested: suggested,
                           onFold: { choose(.fold, table: table) },
                           onMiddle: { choose(owed == 0 ? .check : .call, table: table) },
                           onRaise: {
            guard let minimumRaise else { return }
            raiseAmount = minimumRaise
            requestFeedback(.tick)
            withDockMotion {
                hint.dismiss()
                raising = true
            }
        })
            // The row keeps its space while the hint is open or unavailable, so the
            // betting actions never move when it opens or closes.
            if hintBelowActions {
                hintButton(fullWidth: true, action: belowHint ?? {})
                    .opacity(belowHint == nil ? 0 : 1)
                    .disabled(belowHint == nil)
                    .accessibilityHidden(belowHint == nil)
            }
        }
    }

    /// A dock change the learner asked for, animated with the table making room for it.
    private func withDockMotion(_ change: () -> Void) {
        withAnimation(reduceMotion ? nil : GT.Motion.change, change)
    }

    static func role(of action: PracticeAction) -> GTActionRole {
        switch action {
        case .fold: .fold
        case .check, .call: .passive
        case .raise: .aggressive
        }
    }

    private func actionSlots(owed: Int, price: Int, allIn: Bool, bet: Bool,
                             foldEnabled: Bool, middleEnabled: Bool, raiseEnabled: Bool,
                             reason: String, raiseReason: String? = nil, suggested: GTActionRole? = nil,
                             onFold: @escaping () -> Void,
                             onMiddle: @escaping () -> Void, onRaise: @escaping () -> Void) -> some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 8))
            : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            freeAction(language.text("폴드", "Fold"), price: "", role: .fold,
                       enabled: foldEnabled, suggested: suggested == .fold,
                       reason: owed == 0 ? language.text("더 낼 칩이 없어서 폴드하지 않아도 돼요", "Nothing to call, so there's no need to fold") : reason,
                       action: onFold)
                .accessibilityIdentifier("free-fold")
            freeAction(owed == 0 ? language.text("체크", "Check")
                       : allIn ? language.text("올인", "All in") : language.text("콜", "Call"),
                       price: owed == 0 ? "" : language.text("\(price)칩", "\(price)"), role: .passive,
                       enabled: middleEnabled, suggested: suggested == .passive, reason: reason, action: onMiddle)
                .accessibilityIdentifier(owed == 0 ? "free-check" : "free-call")
            freeAction(bet ? language.text("벳", "Bet") : language.text("레이즈", "Raise"),
                       price: "", role: .aggressive, enabled: raiseEnabled,
                       suggested: suggested == .aggressive, reason: raiseReason ?? reason,
                       action: onRaise)
                .accessibilityIdentifier("free-raise")
        }
    }

    private func freeAction(_ title: String, price: String, role: GTActionRole,
                            enabled: Bool, suggested: Bool = false, reason: String,
                            action: @escaping () -> Void) -> some View {
        let meaning: String = switch role {
        case .fold: language.text("이번 판 포기", "Give up")
        case .passive: title == language.text("올인", "All in")
            ? language.text("남은 칩 모두", "All your chips")
            : price.isEmpty ? language.text("칩 없이 넘기기", "Pass for free") : language.text("금액 맞추기", "Match the bet")
        case .aggressive: title == language.text("벳", "Bet")
            ? language.text("먼저 걸기", "Bet first") : language.text("더 올리기", "Bet more")
        }
        return GTActionButton(title: title, price: price, role: role,
                       freeTablePresentation: true, secondaryTitle: meaning, cancelOnDrag: true,
                       minHeight: 87, action: action)
            .overlay {
                // The hint's pick: a green edge, so the suggestion is visible without covering the price.
                if suggested {
                    RoundedRectangle(cornerRadius: GT.Radius.control, style: .continuous)
                        .strokeBorder(GT.green, lineWidth: 2.5)
                        .allowsHitTesting(false)
                }
            }
            .disabled(!enabled).opacity(enabled ? 1 : 0.45)
            .accessibilityHint(enabled ? actionMeaning(role, price: price) : reason)
            .accessibilityValue(suggested ? language.text("힌트가 고른 선택", "Hint's pick") : "")
    }

    private func actionMeaning(_ role: GTActionRole, price: String) -> String {
        switch role {
        case .fold: language.text("카드를 내려놓고 이번 핸드를 포기해요", "Give up your cards and this hand")
        case .passive: price.isEmpty
            ? language.text("칩을 더 내지 않고 넘겨요", "Pass without adding chips")
            : language.text("\(price)칩을 내고 계속해요", "Add \(price == "1" ? "1 chip" : "\(price) chips") to stay in")
        case .aggressive: language.text("금액을 골라 더 올려요", "Choose an amount to increase the bet")
        }
    }

    /// From AX3 up the Hint button leaves the turn header and sits under the actions as a
    /// full-width row, where it can't be cut off beside a large title.
    private var hintBelowActions: Bool { typeSize >= .accessibility3 }

    private func hintButton(fullWidth: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(language.text("힌트", "Hint"), systemImage: "lightbulb")
                .fixedSize(horizontal: !fullWidth, vertical: fullWidth)
                .font(GT.semibold(14)).foregroundStyle(GT.supportInk)
                .padding(.horizontal, GT.Space.related).frame(maxWidth: fullWidth ? .infinity : nil, minHeight: 36)
                .background(GT.supportFill, in: RoundedRectangle(cornerRadius: GT.Radius.control))
                .overlay(RoundedRectangle(cornerRadius: GT.Radius.control).strokeBorder(GT.supportEdge, lineWidth: 1))
                .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(GTPress())
        .gtTablePartTextCap()
        .accessibilityHint(language.text("초보자 차트가 고를 선택을 보여 줘요", "Shows what the beginner chart would pick"))
        .accessibilityIdentifier("free-hint-show")
    }

    private func raiseHeader(_ sizing: FreeRaisePresentation, amount: Int,
                             onCancel: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if typeSize.isAccessibilitySize {
                raiseBack(onCancel: onCancel)
                raiseAmountTitle(sizing, amount: amount, besideControls: false)
            } else {
                HStack(alignment: .center, spacing: 8) {
                    raiseBack(onCancel: onCancel)
                    raiseAmountTitle(sizing, amount: amount, besideControls: true)
                }
            }
            ScrollView {
                Text(sizing.context(amount: amount, language: language))
                    .font(GT.body(13)).foregroundStyle(GT.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("free-raise-context")
            }
            .frame(height: raiseContextHeight)
            .accessibilityIdentifier("free-raise-context-scroll")
        }
        .padding(.top, typeSize.isAccessibilitySize
                 ? min(GT.Space.sheet, GT.TextRole.title(18).inkLeading(in: language) * frontTitleMetric / 18) : 0)
    }

    private func raiseBack(onCancel: @escaping () -> Void) -> some View {
        Button(action: onCancel) {
            ChromeGlyph(symbol: "chevron.left")
        }
        .buttonStyle(GTPress())
        .accessibilityLabel(language.text("금액 선택 닫기", "Back to actions"))
        .accessibilityIdentifier("free-raise-cancel")
    }

    @ViewBuilder
    private func raiseAmountTitle(_ sizing: FreeRaisePresentation, amount: Int,
                                  besideControls: Bool) -> some View {
        let title = Text(sizing.title(amount: amount, language: language))
            .font(GT.title(24).monospacedDigit()).foregroundStyle(GT.ink)
            .fixedSize(horizontal: false, vertical: true)
            .contentTransition(.numericText())
            .frame(maxWidth: .infinity, minHeight: besideControls ? raiseAmountHeight : nil, alignment: .leading)
            .accessibilityIdentifier("free-raise-amount")
        if besideControls {
            ScrollView { title }
                .frame(height: raiseAmountHeight)
                .accessibilityIdentifier("free-raise-amount-scroll")
        } else {
            // On its own row a wrapped title grows to AX3; the dock scrolls at these sizes.
            FreeRaiseRowTitle(title: title,
                              frontInkTop: GT.TextRole.title(18).inkLeading(in: language) * frontTitleMetric / 18)
                .gtTablePartTextCap()
        }
    }

    private func raisePanel(_ table: PracticeTableState) -> some View {
        let sizing = FreeRaisePresentation(table: table)
        let amount = max(sizing.minimum, min(sizing.maximum, raiseAmount))
        return raiseBody(sizing, amount: amount, onAmount: { raiseAmount = $0 }, onStep: { delta in
            let current = max(sizing.minimum, min(sizing.maximum, raiseAmount))
            if delta < 0, current > sizing.minimum { raiseAmount = current - 1 }
            if delta > 0, current < sizing.maximum { raiseAmount = current + 1 }
        }, onConfirm: {
            raising = false
            choose(.raise(to: amount), table: table)
        })
    }

    private func raiseBody(_ sizing: FreeRaisePresentation, amount: Int,
                           onAmount: @escaping (Int) -> Void, onStep: @escaping (Int) -> Void,
                           onConfirm: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if typeSize.isAccessibilitySize {
                ScrollView(.horizontal) { raisePresets(sizing, amount: amount, width: nil, onAmount: onAmount) }
                    .accessibilityIdentifier("free-raise-presets")
            } else {
                GeometryReader { geometry in
                    raisePresets(sizing, amount: amount, width: max(0, (geometry.size.width - 24) / 5), onAmount: onAmount)
                }
                .frame(height: 62)
            }
            let confirm = PrimaryCTAButton(title: amount == sizing.maximum
                ? language.text("올인 \(amount)", "All in \(amount)")
                : sizing.title(amount: amount, language: language), action: onConfirm)
                .accessibilityIdentifier("free-raise-confirm")
            let minus = raiseStep("−", enabled: amount > sizing.minimum, spoken: language.text("1칩 줄이기", "Decrease by 1 chip"),
                                  wide: hintBelowActions) { onStep(-1) }
                .accessibilityIdentifier("free-raise-minus")
            let plus = raiseStep("+", enabled: amount < sizing.maximum, spoken: language.text("1칩 늘리기", "Increase by 1 chip"),
                                 wide: hintBelowActions) { onStep(1) }
                .accessibilityIdentifier("free-raise-plus")
            if hintBelowActions {
                // At the largest sizes the amount button takes its own row, so neither
                // it nor the steppers are squeezed or cut off.
                VStack(spacing: 8) {
                    confirm
                    HStack(spacing: 8) { minus; plus }
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.bottom, GT.Space.compact)
            } else {
                HStack(alignment: .bottom, spacing: 8) {
                    minus
                    confirm
                    plus
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, typeSize.isAccessibilitySize ? GT.Space.compact : 0)
            }
        }
    }

    private func raisePresets(_ sizing: FreeRaisePresentation, amount: Int, width: CGFloat?,
                              onAmount: @escaping (Int) -> Void) -> some View {
        HStack(spacing: 6) {
            ForEach(Array(sizing.presets.enumerated()), id: \.offset) { index, preset in
                let legal = (sizing.minimum...sizing.maximum).contains(preset.amount)
                Button { if legal { onAmount(preset.amount) } } label: {
                    VStack(spacing: 4) {
                        Text(language.text("\(preset.amount)칩", "\(preset.amount)")).font(GT.title(14).monospacedDigit())
                        Text(language == .korean ? preset.korean : preset.english).font(GT.semibold(11))
                    }
                    .fixedSize(horizontal: typeSize.isAccessibilitySize, vertical: true)
                    .padding(.horizontal, 8).padding(.vertical, 10)
                    .frame(width: width).frame(minHeight: 44)
                    .foregroundStyle(amount == preset.amount ? GT.onCTA : GT.ink)
                    .background(amount == preset.amount ? GT.cta : GT.surface,
                                in: RoundedRectangle(cornerRadius: GT.Radius.control))
                    .overlay(RoundedRectangle(cornerRadius: GT.Radius.control)
                        .strokeBorder(GT.borderStrong, lineWidth: 1))
                }
                .buttonStyle(GTPress()).disabled(!legal).opacity(legal ? 1 : 0.45)
                .accessibilityIdentifier("free-raise-preset-\(index)")
                .accessibilityAddTraits(amount == preset.amount ? .isSelected : [])
                .accessibilityHint(legal ? "" : preset.amount < sizing.minimum
                    ? language.text("최소 레이즈 금액보다 작아요", "Below the minimum raise")
                    : language.text("남은 칩보다 커요", "More than your remaining chips"))
            }
        }
    }

    private func raiseStep(_ title: String, enabled: Bool, spoken: String, wide: Bool = false,
                           action: @escaping () -> Void) -> some View {
        Button {
            guard enabled, scenePhase == .active else { return }
            action()
        } label: {
            Image(systemName: title == "−" ? "minus" : "plus")
                .font(.system(size: 24, weight: .semibold)).foregroundStyle(GT.ink)
                .frame(width: wide ? nil : 54).frame(maxWidth: wide ? .infinity : nil)
                .frame(minHeight: 54, maxHeight: wide ? 54 : .infinity)
                .background { GTDockControlBackground() }
        }
        .buttonStyle(GTPress(pressedScale: 0.97))
        .buttonRepeatBehavior(.enabled)
        .disabled(!enabled || scenePhase != .active).opacity(enabled ? 1 : 0.45)
        .accessibilityLabel(spoken)
        .accessibilityHint(enabled ? "" : title == "−"
            ? language.text("최소 레이즈 금액이에요", "At the minimum raise")
            : language.text("남은 칩 전부를 선택했어요", "All your remaining chips are selected"))
    }

    private func continueAfterHand(_ table: PracticeTableState) {
        // A bot can finish the next hand immediately, putting Next hand under the second tap.
        guard presentationTable?.handID == table.handID, table.review != nil,
              !isReplaying(table), model.saveError == nil, acceptsNewTap,
              !reduceMotion || !handAdvanceLocked else { return }
            if table.isGameOver {
                onNewTable()
                return
            }
            if table.handLimit == nil, (table.handNumber + 1) % 20 == 0, restDoneHandID != table.handID {
                restHandID = table.handID
                return
            }
            previousHand = table
            #if DEBUG
            if demoTable != nil, ProcessInfo.processInfo.environment["GT_DEMO_FREE_MOTION"] != nil {
                var next = table
                do {
                    try next.nextHand(handID: "\(table.handID)-next")
                    demoTable = next
                } catch { failure = true }
                return
            }
            #endif
            if perform({
                try model.nextTableHand(handID: UUID().uuidString, after: table.handID, expectedEpoch: epoch)
        }) {
            lastActionCommit = ProcessInfo.processInfo.systemUptime
            if reduceMotion { handAdvanceLocked = true }
            requestFeedback(.commit(allIn: false))
        }
    }

    /// Keeps the settled hands whose review has a step worth a second look.
    private func countSettledHand(_ table: PracticeTableState) {
        guard table.handLimit == nil, table.review != nil, !countedHands.contains(table.handID) else { return }
        countedHands.insert(table.handID)
        if PracticeHandCoach.steps(for: table).contains(where: { $0.verdict == .risky }) { handsToReview.append(table) }
    }

    /// A light card in place of the result body: it never covers a hand in play. The dock's
    /// header is its title.
    private func restCard(_ table: PracticeTableState) -> some View {
        let hands = table.handNumber + 1
        let line = Text(language.text("이 테이블에서 핸드 \(hands)개를 마쳤어요.", "You've played \(hands) hands at this table."))
            .font(GT.body(15)).foregroundStyle(GT.inkSecondary)
        let keepPlaying = PrimaryCTAButton(title: language.text("계속하기", "Keep playing")) {
            restDoneHandID = table.handID
            restHandID = nil
            continueAfterHand(table)
        }
        .accessibilityIdentifier("free-rest-continue")
        let stop = SecondaryCTAButton(title: language.text("그만하기", "Stop here")) {
            restHandID = nil
            closeTable()
        }
        .accessibilityIdentifier("free-rest-stop")
        return VStack(alignment: .leading, spacing: typeSize.isAccessibilitySize ? 12 : 0) {
            // With hands to look back on or without, the text takes the 44 points the
            // result's links had, so the buttons stay where they were.
            Group {
                if handsToReview.isEmpty {
                    line
                } else {
                    let count = handsToReview.count
                    Button { showHandsToReview = true } label: {
                        VStack(alignment: .leading, spacing: 0) {
                            line
                            Text(language.text("돌아볼 만한 핸드 \(count)개 보기 ›",
                                               count == 1 ? "See 1 hand worth another look ›"
                                                   : "See \(count) hands worth another look ›"))
                                .font(GT.semibold(15)).underline().foregroundStyle(GT.ink)
                        }
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .topLeading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(GTPress())
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("free-rest-summary")
            .frame(minHeight: 44, alignment: .topLeading)
            if typeSize.isAccessibilitySize {
                VStack(spacing: 10) { keepPlaying; stop }
            } else {
                // Where the result had "Next hand", so a second tap there keeps playing.
                StepSplit(hasPrevious: true, share: 0.42) { stop; keepPlaying }
            }
        }
    }

    private func awaitsQuestAnswer(_ table: PracticeTableState) -> Bool {
        model.freePlayQuestAwaitsAnswer(handID: table.handID)
    }

    private func requestReview(_ destination: ReviewDestination, table: PracticeTableState) {
        if awaitsQuestAnswer(table) {
            guard !isReplaying(table), model.saveError == nil else { return }
            reviewChoice = destination
        } else {
            openReview(destination, handID: table.handID)
        }
    }

    private func openReview(_ destination: ReviewDestination, handID: String) {
        guard scenePhase == .active, epoch == model.epoch,
              let table = presentationTable, table.handID == handID else { return }
        let awaiting = awaitsQuestAnswer(table)
        if awaiting && (isReplaying(table) || model.saveError != nil) { return }
        pendingReview = nil
        guard model.prepareFreePlayReview(handID: handID, expectedEpoch: epoch) else {
            if awaiting && model.saveError != nil { pendingReview = (handID, destination) }
            return
        }
        switch destination {
        case .recap: progressSheet = .review
        case .history: progressSheet = .history
        }
    }

    private func openGameArchive() {
        pendingReview = nil
        showGameReview = true
    }

    private func closeTable() {
        pendingReview = nil
        onClose()
    }

    private func result(_ review: PracticeTableReview, table: PracticeTableState) -> some View {
        resultBody(net: netChips(review), gameOver: table.isGameOver, onNext: {
            continueAfterHand(table)
        }, onReview: {
            requestReview(.recap, table: table)
        }, onRerun: canRunAgain(table) ? { progressSheet = .rerun } : nil, onChange: onNewTable,
                   quest: awaitsQuestAnswer(table) ? (table.handNumber + 1, { openQuest(table) }) : nil) {
            Group {
                if !awaitsQuestAnswer(table) {
                    if typeSize.isAccessibilitySize {
                        quickRanks(review, table: table)
                        FreePotBreakdown(review: review)
                    } else if FreePotBreakdown.explains(review) {
                        FreePotBreakdown(review: review, isExpanded: Binding(
                            get: { openPotsHandID == table.handID },
                            set: { openPotsHandID = $0 ? table.handID : nil }))
                    }
                }
                if table.isGameOver {
                    Text(FreeTableWords.standing(table, language: language))
                        .font(GT.semibold(14)).foregroundStyle(GT.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("free-game-over")
                } else if !table.usesKnockouts, table.seats.contains(where: { $0.stack == 0 }) {
                    Text(language.text("칩이 없는 자리는 다음 핸드 전에 \(table.startingStack)칩을 새로 받아요.",
                                       "Seats with no chips get \(table.startingStack) before the next hand."))
                        .font(GT.body(13)).foregroundStyle(GT.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.bottom, typeSize.isAccessibilitySize ? 0 : 12)
        }
    }

    /// D84: a showdown can be dealt out again. The page shows who won, so it waits for a quest
    /// that asks the learner to work that out.
    private func canRunAgain(_ table: PracticeTableState) -> Bool {
        !awaitsQuestAnswer(table) && table.review.flatMap(HandRerunSpot.init) != nil
    }

    private func resultHeadline(_ review: PracticeTableReview, table: PracticeTableState) -> String {
        if awaitsQuestAnswer(table) { return language.text("핸드 완료", "Hand complete") }
        let winners = Set(review.pots.flatMap(\.winners))
        if winners.count > 1 { return sharedPots(review, boardPlays: review.boardPlays) }
        // The seats already name each kind of hand. When they read the same, only this says why.
        let decider = review.showdownDecider?.phrase(in: language)
        if winners == [0], let hand = shownHand(0, review: review, table: table) {
            if let decider { return language.text("\(KO.instrumental(decider)) 이겼어요", "Won on \(decider)") }
            let name = DrillTerms.handWithArticle(hand, in: language)
            return language.text("\(KO.instrumental(name)) 이겼어요", "Won with \(name)")
        }
        if let winner = winners.first {
            if !Self.wentToShowdown(review) {
                let seated = review.holeCards.indices.filter { !review.holeCards[$0].isEmpty }
                return FreeTableWords.foldWin(winner, seated: seated, language: language)
            }
            if let decider {
                return language.text("\(KO.subject(seatName(winner))) \(KO.instrumental(decider)) 이겼어요",
                                     "\(seatName(winner)) wins on \(decider)")
            }
            if review.showdownKindsMatch, let hand = shownHand(winner, review: review, table: table) {
                let name = DrillTerms.handWithArticle(hand, in: language)
                return language.text("\(KO.subject(seatName(winner))) \(KO.instrumental(name)) 이겼어요",
                                     "\(seatName(winner)) wins with \(name)")
            }
            return bareWin(winner)
        }
        return language.text("핸드 결과", "Hand result")
    }

    /// Who won and no more, for when the reason does not fit beside the chips. Nil when the seats
    /// read the same: only the headline says why, so it takes a second line.
    private func shortTitle(_ table: PracticeTableState) -> String? {
        guard !isReplaying(table), restHandID != table.handID, !awaitsQuestAnswer(table),
              let review = table.review else { return nil }
        let winners = Set(review.pots.flatMap(\.winners))
        if winners.count > 1 { return sharedPots(review, boardPlays: false) }
        return review.showdownKindsMatch ? nil : winners.first.map(bareWin)
    }

    private func sharedPots(_ review: PracticeTableReview, boardPlays: Bool) -> String {
        FreeTableWords.sharedPots(review.displayedPots.map(\.winners), boardPlays: boardPlays, language: language)
    }

    private func bareWin(_ seat: Int) -> String {
        seat == 0 ? language.text("이겼어요", "You won")
            : language.text("\(KO.subject(seatName(seat))) 이겼어요", "\(seatName(seat)) wins")
    }

    /// The best five a seat turned over. Nil after a fold or without a showdown.
    private func shownHand(_ seat: Int, review: PracticeTableReview, table: PracticeTableState) -> HandBrief? {
        guard Self.wentToShowdown(review), review.board.count == 5,
              !table.seats[seat].folded,
              let cards = Card.parse((review.holeCards[seat] + review.board).joined()), cards.count == 7
        else { return nil }
        return bestHand(cards)
    }

    private func showdownRank(_ seat: Int, review: PracticeTableReview, table: PracticeTableState) -> String? {
        shownHand(seat, review: review, table: table).map { hand in
            hand.category == 0 ? DrillTerms.hand(hand, in: language)
                : FreeTableWords.handCategory(hand.category, language: language)
        }
    }

    private func quickRanks(_ review: PracticeTableReview, table: PracticeTableState) -> some View {
        let winners = Set(review.pots.flatMap(\.winners))
        return VStack(alignment: .leading, spacing: 5) {
            ForEach(0..<table.seatCount, id: \.self) { seat in
                let out = table.isOut(seat, settled: true)
                let rank = showdownRank(seat, review: review, table: table)
                    ?? (table.isOut(seat, settled: false) ? language.text("탈락", "Out")
                        : table.seats[seat].folded ? language.text("폴드", "Folded")
                        : winners.contains(seat) ? language.text("팟 획득", "Won a pot") : nil)
                // The headline names my winning hand, unless a deciding card settled it.
                if let rank, seat != 0 || winners != [0] || review.showdownDecider != nil {
                    let label = seat == 0 ? language.text("내 패", "Your hand") : seatName(seat)
                    Divider()
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 8) {
                            Text(label).font(GT.semibold(14))
                            Spacer(minLength: 8)
                            Text(rank).font(GT.body(14))
                            if out && !table.isOut(seat, settled: false) {
                                Text(language.text("탈락", "Out")).font(GT.semibold(12))
                            }
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(label).font(GT.semibold(14))
                            Text(rank).font(GT.body(14))
                            if out && !table.isOut(seat, settled: false) {
                                Text(language.text("탈락", "Out")).font(GT.semibold(12))
                            }
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("free-result-rank-\(seat)")
                }
            }
        }
    }

    private func resultBody<Prose: View>(net: Int, gameOver: Bool,
                                        onNext: @escaping () -> Void, onReview: @escaping () -> Void,
                                        onRerun: (() -> Void)?,
                                        onChange: @escaping () -> Void, quest: (hands: Int, open: () -> Void)?,
                                        @ViewBuilder prose: () -> Prose) -> some View {
        // At table sizes the links' own 44 points are the room around them, which keeps a
        // plain result as tall as the learner's turn.
        VStack(alignment: .leading, spacing: typeSize.isAccessibilitySize ? 10 : 0) {
            // F17: the chips are a small fact; the way back to the choices comes first.
            VStack(alignment: .leading, spacing: 4) {
                if typeSize.isAccessibilitySize {
                    netLabel(net).frame(maxWidth: .infinity, alignment: .leading)
                }
                let review = resultLink(language.text("내 선택 돌아보기 ›", "Review your choices ›"),
                                        id: "free-review", action: onReview)
                if let onRerun {
                    let rerun = resultLink(language.text("보드 다시 깔아 보기 ›", "Run it again ›"),
                                           id: "free-rerun", action: onRerun)
                    // One row while both labels fit, so the second link adds no height.
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: GT.Space.card) {
                            review.fixedSize()
                            Spacer(minLength: 0)
                            rerun.fixedSize()
                        }
                        VStack(alignment: .leading, spacing: 0) { review; rerun }
                    }
                } else {
                    review
                }
            }
            if typeSize.isAccessibilitySize {
                ScrollView {
                    VStack(alignment: .leading, spacing: 10, content: prose)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                // Keep this inner scroller shorter than the compact result dock at large type.
                .frame(height: min(resultProseHeight, 156))
                .accessibilityIdentifier("free-result-prose")
            } else {
                prose()
            }
            if let quest {
                VStack(alignment: .leading, spacing: 4) {
                    Text(language.text("내 패의 가장 높은 족보는 뭘까요?", "Can you name your best hand?"))
                        .font(GT.body(15)).foregroundStyle(GT.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    SecondaryCTAButton(title: language.text("풀어 보기", "Try it"), action: quest.open)
                        .disabled(model.saveError != nil)
                        .accessibilityHint(language.text("쇼다운에서 만든 내 패의 족보를 골라요.",
                                                         "Name the best hand you made at showdown."))
                        .accessibilityIdentifier("free-quest")
                    Text(language.text("마친 핸드 \(quest.hands)개", quest.hands == 1 ? "1 hand played" : "\(quest.hands) hands played"))
                        .font(GT.body(13)).foregroundStyle(GT.inkSecondary)
                        .accessibilityIdentifier("free-session-count")
                }
                .padding(.bottom, typeSize.isAccessibilitySize ? 0 : 12)
            }
            let next = PrimaryCTAButton(title: gameOver ? language.text("새 게임", "New game")
                                                        : language.text("다음 핸드", "Next hand"), action: onNext)
                .disabled(reduceMotion && handAdvanceLocked)
                .accessibilityIdentifier(gameOver ? "free-new-game" : "free-next-hand")
            let other = SecondaryCTAButton(title: gameOver ? language.text("게임 돌아보기", "Review game")
                                                           : language.text("새 테이블", "New table"),
                                           action: gameOver ? openGameArchive : onChange)
                .accessibilityIdentifier(gameOver ? "free-review-game" : "free-change-table")
            if typeSize.isAccessibilitySize {
                VStack(spacing: 10) { next; other }
            } else {
                // The grey button keeps the leading side it has in every other flow.
                StepSplit(hasPrevious: true, share: 0.42) { other; next }
            }
        }
    }

    private func resultLink(_ title: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(GT.semibold(15)).underline().foregroundStyle(GT.ink)
                .fixedSize(horizontal: false, vertical: true)
                // Midway between the headline above and the buttons below.
                .padding(.bottom, typeSize.isAccessibilitySize ? 0 : 16)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(GTPress())
        .accessibilityIdentifier(id)
    }

    // MARK: Acting

    private var acceptsNewTap: Bool {
        // In Reduce Motion a new decision or another result can replace the tapped control immediately.
        !reduceMotion || ProcessInfo.processInfo.systemUptime - lastActionCommit >= 0.22
    }

    private func choose(_ action: PracticeAction, table: PracticeTableState) {
        guard presentationTable == table, !isReplaying(table), acceptsNewTap else { return }
        hint.dismiss()
        let allIn: Bool
        switch action {
        case .call: allIn = table.amountToCall == table.seats[0].stack
        case let .raise(to: amount): allIn = amount == table.seats[0].streetCommitted + table.seats[0].stack
        default: allIn = false
        }
        if perform({
            try model.applyTableAction(action, actionID: "\(table.handID)-learner-\(table.events.count)",
                                       handID: table.handID, expectedEpoch: epoch)
        }) {
            lastActionCommit = ProcessInfo.processInfo.systemUptime
            requestFeedback(.commit(allIn: allIn))
        }
    }

    @discardableResult private func perform(_ operation: () throws -> Bool) -> Bool {
        do {
            let accepted = try operation()
            if !accepted, model.saveError == nil { failure = true }
            return accepted
        } catch { failure = true; return false }
    }

    // MARK: Replay

    private func resetPlan(_ table: PracticeTableState, shown: Int) {
        let plan = FreeTableReplayPlan(table: table, previous: previousHand, reduceMotion: reduceMotion)
        replayPlan = plan
        replayCursor = FreeTableReplayCursor(elapsed: plan.boundary(after: shown),
            cueIndex: plan.cues.prefix { $0.time <= plan.boundary(after: shown) }.count)
    }

    private func visualProjection(_ table: PracticeTableState) -> FreeTableReplayProjection? {
        guard let plan = replayPlan, plan.table.handID == table.handID else { return nil }
        return replayCursor.projection(plan: plan)
    }

    private func stopReplay() {
        replayGeneration += 1
        replay?.cancel()
        replay = nil
    }

    /// One active clock owns all visual progress. Inactivity leaves its cursor in place.
    private func startReplay() {
        stopReplay()
        guard scenePhase == .active else { return }
        #if DEBUG
        if demoTable != nil, ProcessInfo.processInfo.environment["GT_DEMO_FREE_MOTION"] == nil { return }
        if ProcessInfo.processInfo.environment["GT_DEMO_FREE_MOTION_FREEZE"] != nil { return }
        if ProcessInfo.processInfo.environment["GT_DEMO_FREE_MOTION_MANUAL"] != nil, !motionStarted { return }
        #endif
        guard let table = presentationTable else { return }
        var plan = FreeTableReplayPlan(table: table, previous: previousHand, reduceMotion: reduceMotion)
        if let old = replayPlan, old.table.handID == table.handID {
            plan.preservePrefix(from: old, at: replayCursor.elapsed)
        }
        replayPlan = plan
        #if DEBUG
        let playsDiagnosticPhases = demoTable != nil
        #else
        let playsDiagnosticPhases = false
        #endif
        if reduceMotion && !playsDiagnosticPhases {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                _ = replayCursor.advance(by: plan.duration, plan: plan)
                shownSteps = plan.projection(at: replayCursor.elapsed).shownSteps
                thinkingSeat = nil
            }
        }
        let generation = replayGeneration
        replay = Task { @MainActor in
            var last = ProcessInfo.processInfo.systemUptime
            while !Task.isCancelled, generation == replayGeneration, scenePhase == .active,
                  replayCursor.elapsed < plan.duration {
                do { try await Task.sleep(for: .milliseconds(16)) } catch { return }
                guard !Task.isCancelled, generation == replayGeneration, scenePhase == .active else { return }
                let now = ProcessInfo.processInfo.systemUptime
                let requests = replayCursor.advance(by: (now - last) * 1000 * replaySpeed, plan: plan)
                last = now
                let projection = replayCursor.projection(plan: plan)
                shownSteps = projection.shownSteps
                thinkingSeat = projection.thinkingSeat
                for request in requests { requestFeedback(request) }
            }
            guard !Task.isCancelled, generation == replayGeneration else { return }
            thinkingSeat = nil
            if table.currentSeat == 0, table.review == nil, !table.legalActions.isEmpty {
                let decision = "\(table.handID)-\(table.events.count)"
                if decision != lastTurn { lastTurn = decision; requestFeedback(.yourTurn) }
            }
        }
    }

    private func cancelFeedback() {
        feedbackTask?.cancel()
        feedbackTask = nil
        feedback.invalidate()
    }

    private func requestFeedback(_ kind: TableFeedbackKind) {
        guard scenePhase == .active else { return }
        feedback.request(kind, at: ProcessInfo.processInfo.systemUptime * 1000)
        guard feedbackTask == nil, let deadline = feedback.deadline else { return }
        let generation = feedback.generation
        feedbackTask = Task { @MainActor in
            let remaining = max(0, deadline - ProcessInfo.processInfo.systemUptime * 1000)
            do { try await Task.sleep(for: .milliseconds(remaining)) } catch { return }
            guard !Task.isCancelled, scenePhase == .active, generation == feedback.generation else { return }
            feedbackPulse = feedback.emit(at: ProcessInfo.processInfo.systemUptime * 1000, generation: generation)
            feedbackTask = nil
        }
    }

    #if DEBUG
    private func configureMotion() -> Bool {
        let env = ProcessInfo.processInfo.environment
        guard let kind = env["GT_DEMO_FREE_MOTION"] else { return false }
        do {
            let table: PracticeTableState
            if kind.hasPrefix("deal-") {
                var fresh = PracticeTableState(seed: 97, styles: Array(repeating: .station, count: max(1, (Int(kind.suffix(1)) ?? 4) - 1)), handID: kind)
                try fresh.advanceBots()
                table = fresh
            } else { table = try FreeTableReplayFixtures.table(kind) }
            demoTable = table
            shownHandID = table.handID
            shownSteps = 0
            replaySpeed = env["GT_DEMO_FREE_MOTION_SPEED"].flatMap(Double.init) ?? 1
            resetPlan(table, shown: 0)
            if let start = env["GT_DEMO_FREE_MOTION_START"], let plan = replayPlan {
                let phase = plan.phases.first { String(describing: $0.work).hasPrefix(start) }
                let fraction = env["GT_DEMO_FREE_MOTION_FRACTION"].flatMap(Double.init) ?? 0
                let time = (phase?.start ?? 0) + (phase?.duration ?? 0) * max(0, min(1, fraction))
                replayCursor.elapsed = time
                replayCursor.cueIndex = plan.cues.prefix { $0.time < time }.count
                shownSteps = plan.projection(at: time).shownSteps
            }
            if let time = env["GT_DEMO_FREE_MOTION_TIME"].flatMap(Double.init), let plan = replayPlan {
                replayCursor.elapsed = time
                shownSteps = plan.projection(at: time).shownSteps
            }
            startReplay()
            return true
        } catch { preconditionFailure("Invalid legal motion fixture: \(kind): \(error)") }
    }

    /// Frozen public replay prefixes for screenshot inspection; never writes the app store.
    private func configureDemoPhase(_ current: PracticeTableState) -> Bool {
        guard let phase = ProcessInfo.processInfo.environment["GT_DEMO_FREE_PHASE"] else { return false }
        let styles = current.computerSeats.map(\.style)
        let backTab = ProcessInfo.processInfo.environment["GT_DEMO_FREE_BACK"]
        let seed = ProcessInfo.processInfo.environment["GT_DEMO_FREE_SEED"].flatMap(UInt64.init) ?? 97
        var fixture = PracticeTableState(seed: seed, styles: styles, handID: "demo-face")
        if phase == "result-fold" {
            fixture = PracticeTableState(seed: 31, styles: [.station], handID: "demo-fold-review")
            try? fixture.apply(.fold, actionID: "demo-hero-fold")
            precondition(fixture.review != nil, "Fold review fixture must settle")
        } else if phase == "result-review" {
            fixture = PracticeTableState(seed: 31, styles: [.station], handID: "demo-review-one")
            try? fixture.apply(.fold, actionID: "demo-hand-one-fold")
            try? fixture.nextHand(handID: "demo-review-two")
            try? fixture.apply(.call, actionID: "demo-computer-limp")
            try? fixture.apply(.check, actionID: "demo-hero-check")
            for index in 0..<3 {
                try? fixture.apply(.check, actionID: "demo-hero-check-\(index)")
                try? fixture.apply(.raise(to: 2), actionID: "demo-computer-bet-\(index)")
                try? fixture.apply(.call, actionID: "demo-hero-call-\(index)")
            }
            precondition(fixture.review?.board.count == 5, "Review fixture must be a legal settled showdown")
        } else if phase == "result-tie" {
            fixture = PracticeTableState(seed: 311, styles: [.station, .station, .station], handID: "demo-tie")
        }
        if phase.hasPrefix("raise-postflop") {
            fixture = PracticeTableState(seed: phase == "raise-postflop-raise" ? 99 : 97,
                                         styles: [.nit, .station, .lag], handID: "demo-postflop")
        }
        try? fixture.advanceBots()
        if phase == "raise-short-stack" {
            fixture = PracticeTableState(seed: 97, styles: [.station, .station, .station], handID: "demo-short-stack")
            for (index, action) in [PracticeAction.call, .raise(to: 97), .call, .call, .raise(to: 100), .fold].enumerated() {
                try? fixture.apply(action, actionID: "demo-short-\(index)")
            }
            try? fixture.advanceBots()
            try? fixture.nextHand(handID: "demo-short-next")
            precondition(fixture.currentSeat == 0 && fixture.seats[0].stack == 3, "Short-stack fixture must preserve a legal three-chip learner stack")
        } else if phase == "raise-facing" {
            fixture = PracticeTableState(seed: 31, styles: [.station], handID: "demo-raise-facing")
            try? fixture.apply(.call, actionID: "demo-hero-call")
            try? fixture.apply(.raise(to: 4), actionID: "demo-computer-raise")
        } else if phase == "all-in-call" {
            fixture = PracticeTableState(seed: 97, styles: styles, handID: "demo-face")
            try? fixture.apply(.raise(to: 100), actionID: "demo-bot-all-in")
            try? fixture.advanceBots()
        } else if phase == "runout" || phase == "result-all-in" || phase == "short-all-in" {
            for seed in 97..<147 {
                var candidate = PracticeTableState(seed: UInt64(seed), styles: styles, handID: "demo-face")
                try? candidate.advanceBots()
                guard candidate.legalActions.contains(where: { if case .raise = $0 { true } else { false } }) else { continue }
                try? candidate.apply(.raise(to: candidate.seats[0].stack + candidate.seats[0].streetCommitted), actionID: "demo-all-in")
                try? candidate.advanceBots()
                if candidate.review?.board.count == 5,
                   phase != "short-all-in" || (candidate.review?.endingStacks[0] ?? 0) > 100 {
                    fixture = candidate
                    break
                }
            }
        } else if phase == "rest" {
            // A long table at the end of its 20th hand: the rest card shows before the next deal.
            for index in 0..<4000 where !(fixture.review != nil && fixture.handNumber == 19) {
                if fixture.review != nil {
                    if PracticeHandCoach.steps(for: fixture).contains(where: { $0.verdict == .risky }) {
                        handsToReview.append(fixture)
                    }
                    try? fixture.nextHand(handID: "demo-rest-\(index)")
                    try? fixture.advanceBots()
                    continue
                }
                try? fixture.apply(fixture.legalActions.contains(.check) ? .check : .call, actionID: "demo-rest-a-\(index)")
                try? fixture.advanceBots()
            }
            precondition(fixture.review != nil && fixture.handNumber == 19, "Rest demo must settle the 20th hand")
        } else if phase == "dealing" || phase == "result" || phase == "result-tie" || phase.hasPrefix("raise-postflop") {
            for index in 0..<40 where fixture.review == nil {
                let action: PracticeAction = fixture.legalActions.contains(.check) ? .check : .call
                try? fixture.apply(action, actionID: "demo-\(index)")
                try? fixture.advanceBots()
                if (phase == "dealing" || phase.hasPrefix("raise-postflop")), fixture.visibleBoard.count > 0 { break }
            }
        }
        if phase == "short-all-in" {
            try? fixture.nextHand(handID: "demo-short-all-in")
            try? fixture.apply(.raise(to: 80), actionID: "demo-hero-raise")
            try? fixture.apply(.call, actionID: "demo-bot-1-call")
            try? fixture.apply(.call, actionID: "demo-bot-2-call")
            try? fixture.apply(.raise(to: 100), actionID: "demo-bot-short-all-in")
        }
        precondition(phase != "all-in-call" || (fixture.currentSeat == 0 && fixture.amountToCall >= fixture.seats[0].stack), "All-in call demo must require the learner's remaining stack")
        precondition(phase != "short-all-in" || (fixture.currentSeat == 0 && fixture.seats[0].stack > fixture.amountToCall && !fixture.legalActions.contains(where: { if case .raise = $0 { true } else { false } })), "Short all-in demo must block reopening with chips left")
        precondition((phase != "runout" && phase != "result-all-in") || fixture.review?.board.count == 5, "Run-out demo requires a real all-in showdown")
        precondition(phase != "result" || fixture.review != nil, "Result demo must settle")
        precondition(phase != "result-tie" || (fixture.review?.payouts.filter { $0 > 0 }.count ?? 0) >= 3,
                     "Result tie demo must have three public winners")
        let steps = fixture.replaySteps
        let count: Int
        if phase == "computer", let index = steps.firstIndex(where: { step in
            if case let .action(index) = step { return fixture.events[index].seat != 0 && fixture.events[index].action != nil }
            return false
        }), case let .action(eventIndex) = steps[index] {
            count = index
            thinkingSeat = fixture.events[eventIndex].seat
        } else if phase == "dealing" || phase == "runout" {
            count = steps.firstIndex(where: { if case .deal = $0 { true } else { false } }) ?? steps.count
        } else {
            count = steps.count
        }
        precondition(phase != "computer" || thinkingSeat != nil, "Computer demo requires an actual bot action")
        precondition(phase != "dealing" || count < steps.count, "Dealing demo requires an actual deal")
        print("Free dock demo phase=\(phase), shown=\(count)/\(steps.count), seed=\(fixture.seed)")
        if phase.hasPrefix("raise-") {
            let sizing = FreeRaisePresentation(table: fixture)
            precondition(fixture.currentSeat == 0 && sizing.minimum > 0, "Raise demo must be an actual legal learner decision")
            raising = true
            raiseAmount = sizing.minimum
        }
        switch backTab {
        case "rules": progressSheet = .guide()
        case "hand": progressSheet = .history
        case "review": progressSheet = .review
        case "rerun": progressSheet = .rerun
        case "why":
            raising = false
            hint.show(at: PracticeHintPanel.decision(fixture))
            if typeSize.isAccessibilitySize { progressSheet = .hintWhy }
            else { hint.toggleWhy() }
        case .some:
            raising = false
            hint.show(at: PracticeHintPanel.decision(fixture))
        case nil: break
        }
        if phase == "rest" {
            restHandID = fixture.handID
            countedHands = [fixture.handID]
            handsToReview = handsToReview.suffix(3)
            showHandsToReview = ProcessInfo.processInfo.environment["GT_DEMO_REST_HANDS"] == "1"
        }
        demoTable = fixture
        shownHandID = fixture.handID
        shownSteps = count
        return true
    }
    #endif

    private var replaySnapshot: String {
        #if DEBUG
        if ProcessInfo.processInfo.environment["GT_DEMO_FREE_MOTION"] != nil,
           let plan = replayPlan {
            let p = replayCursor.projection(plan: plan)
            let phase = plan.phases.first { $0.end > replayCursor.elapsed }
            return "\(phase.map { String(describing: $0.work) } ?? "finished")|\(Int(replayCursor.elapsed))|\(p.shownSteps)|\(p.frame.stacks)|\(p.pot)|\(p.inTransit)|cue=\(replayCursor.cueIndex)|credits=\(p.credits.sorted { $0.key < $1.key })"
        }
        #endif
        return ""
    }

    private func replayDebugValue(_ visuals: FreeTableVisuals?) -> String {
        #if DEBUG
        let environment = ProcessInfo.processInfo.environment
        if environment["GT_TEST_FREE_PLAY_REVIEW"] != nil,
           environment["GT_TEST_STORE_ID"].flatMap(UUID.init(uuidString:)) != nil {
            return "winnerCards=\(visuals?.winnerCards.count ?? 0)"
        }
        if ProcessInfo.processInfo.environment["GT_DEMO_FREE_MOTION"] != nil {
            return replaySnapshot + "#paused=" + pausedSnapshot + "#resumed=" + resumedSnapshot
                + "#feedback=\(feedbackPulse?.sequence ?? 0):\(String(describing: feedbackPulse?.kind))"
        }
        #endif
        return ""
    }

    // MARK: Words

    private func seatName(_ seat: Int) -> String {
        FreeTableWords.seatName(seat, language: language)
    }

    private func eventDescription(_ event: PracticeEvent) -> String {
        FreeTableWords.event(event, language: language)
    }
}

struct FreeDockChoices: Equatable {
    let owed: Int
    let price: Int
    let allIn: Bool
    let bet: Bool

    init(frame: PracticeTableFrame) {
        let publicBet = frame.streetWager
        owed = max(0, publicBet - frame.streetCommitted[0])
        price = min(owed, frame.stacks[0])
        allIn = owed > 0 && price == frame.stacks[0]
        bet = frame.street != .preflop && publicBet == 0
    }
}

enum FreeTableWords {
    /// The computers have names, so a hand reads like a story about people.
    static func seatName(_ seat: Int, language: LearningLanguage) -> String {
        switch seat {
        case 0: language.text("나", "You")
        case 1: language.text("토마스", "Tom")
        case 2: language.text("마이클", "Mike")
        default: language.text("알렉스", "Alex")
        }
    }

    static func handCategory(_ category: Int, language: LearningLanguage) -> String {
        let korean = ["하이 카드", "원 페어", "투 페어", "트리플", "스트레이트", "플러시",
                      "풀하우스", "포카드", "스트레이트 플러시"]
        let english = ["High card", "One pair", "Two pair", "Three of a kind", "Straight", "Flush",
                       "Full house", "Four of a kind", "Straight flush"]
        return language.text(korean[category], english[category])
    }

    /// What a hand won or lost: "+12 chips", "−1 chip", "±0 chips".
    static func net(_ net: Int, language: LearningLanguage) -> String {
        let sign = net > 0 ? "+" : net < 0 ? "−" : "±"
        return sign + DrillTerms.count(abs(net), language.text("칩", " chips"))
    }

    /// The result when everyone else folded. It says who folded: "폴드로 이겼어요" reads as if the
    /// winner had, and a fold never wins.
    static func foldWin(_ winner: Int, seated: [Int], language: LearningLanguage) -> String {
        let folded = seated.filter { $0 != winner }
        let onlyOne = folded.count == 1
        if winner == 0 {
            let who = onlyOne ? seatName(folded[0], language: language) : "everyone"
            return language.text(onlyOne ? "상대가 폴드해서 이겼어요" : "모두 폴드해서 이겼어요",
                                 "You won: \(who) folded")
        }
        let name = seatName(winner, language: language)
        return onlyOne
            ? language.text("내가 폴드해서 \(KO.subject(name)) 이겼어요", "\(name) wins: you folded")
            : language.text("모두 폴드해서 \(KO.subject(name)) 이겼어요", "\(name) wins: everyone folded")
    }

    /// The result when more than one seat was paid, from each pot's winners, main pot first.
    /// A line without a name is about the learner, so it claims only the part they took.
    static func sharedPots(_ pots: [[Int]], boardPlays: Bool, language: LearningLanguage) -> String {
        guard let mine = pots.firstIndex(where: { $0.contains(0) }) else {
            let names = Set(pots.joined()).sorted().map { seatName($0, language: language) }
            guard let last = names.last, names.count > 1 else { return language.text("핸드 결과", "Hand result") }
            let others = names.dropLast()
            let before = others.count == 1 ? KO.and(others[0]) : others.map { $0 + "," }.joined(separator: " ")
            let korean = "\(before) \(KO.subject(last))"
            let english = "\(others.joined(separator: ", ")) and \(last)"
            return pots.allSatisfy { $0.count == names.count }
                ? language.text("\(korean) 팟을 나눴어요", "\(english) split the pot")
                : language.text("\(korean) 이겼어요", "\(english) win")
        }
        if pots.allSatisfy({ $0.contains(0) }) {
            return boardPlays ? language.text("공용 카드로 팟을 나눴어요", "Split pot on the shared cards")
                : language.text("팟을 나눴어요", "Split pot")
        }
        return switch (mine == 0, pots[mine].count == 1) {
        case (true, true): language.text("메인 팟을 가져갔어요", "Won the main pot")
        case (true, false): language.text("메인 팟을 나눴어요", "Split the main pot")
        case (false, true): language.text("사이드 팟을 가져갔어요", "Won a side pot")
        case (false, false): language.text("사이드 팟을 나눴어요", "Split a side pot")
        }
    }

    static func standing(_ table: PracticeTableState, language: LearningLanguage) -> String {
        let place = table.learnerPlace
        let chips = DrillTerms.count(table.seats[0].stack, language.text("칩", " chips"))
        let ordinal = ["1st", "2nd", "3rd", "4th"][place - 1]
        if table.learnerSharesPlace {
            return language.text("\(table.seatCount)명 중 공동 \(place)등 · \(chips)",
                                 "Tied \(ordinal) of \(table.seatCount) · \(chips)")
        }
        return language.text("\(table.seatCount)명 중 \(place)등 · \(chips)",
                             "\(ordinal) of \(table.seatCount) · \(chips)")
    }

    /// The beginner chart's rule for a hand of this strength. The hint and the hand
    /// review both read it from here.
    /// `comparedTo` is the own share shown beside it; both then keep enough precision to
    /// stay in the right order (D74).
    static func potShare(callCost: Int, pot: Int, comparedTo winShare: Double? = nil,
                         in language: LearningLanguage) -> String {
        if let denominator = PracticeHint.oneIn(callCost: callCost, pot: pot) {
            return language.text("팟의 1/\(denominator)", "1/\(denominator) of the pot")
        }
        let percent = 100 * Double(callCost) / Double(pot)
        if abs(percent - percent.rounded()) < 0.000_001 {
            let value = Int(percent.rounded())
            return language.text("팟의 \(value)%", "\(value)% of the pot")
        }
        let value = winShare.map { WholePercent.comparedTexts(percent, $0 * 100).0 }
            ?? WholePercent.text(percent)
        return language.text("팟의 약 \(value)%", "about \(value)% of the pot")
    }

    /// The share a call needs, in the unit of the own share it stands beside.
    static func neededPercent(callCost: Int, pot: Int, comparedTo winShare: Double? = nil) -> String {
        let percent = 100 * Double(callCost) / Double(pot)
        return (winShare.map { WholePercent.comparedTexts(percent, $0 * 100).0 } ?? WholePercent.text(percent)) + "%"
    }

    static func chartAdvice(_ strength: PracticeCoachStep.Strength, recommendation: PracticeAction?,
                            isRefundedCall: Bool, language: LearningLanguage) -> String {
        if recommendation == .call && isRefundedCall {
            return language.text("받아 주는 상대가 없는 칩은 돌아와요. 이 콜은 무료예요.",
                                 "Unmatched chips come back, so calling here costs nothing.")
        }
        switch (strength, recommendation) {
        case (.premium, .call), (.strong, .call), (.topPair, .call):
            return language.text("지금은 레이즈할 수 없어요. 콜하면 계속할 수 있어요.",
                                 "You can't raise here. Call to stay in the hand.")
        case (.premium, .check), (.strong, .check), (.topPair, .check):
            return language.text("지금은 추가로 걸 수 없어요. 체크하면 계속할 수 있어요.",
                                 "You can't bet here. Check to stay in the hand.")
        default:
            break
        }
        return switch strength {
        case .premium: language.text("강한 시작 패(상위 \(PracticeHandCoach.premiumPercent)%)는 레이즈해요.",
                                     "Raise strong starting hands (the top \(PracticeHandCoach.premiumPercent)%).")
        case .playable: language.text("이 차트는 괜찮은 시작 패면 가격과 관계없이 콜해요. 공짜면 체크해요.",
                                      "The chart calls with decent starting hands regardless of price and checks when free.")
        case .weak: language.text("약한 시작 패는 칩이 들면 포기해요. 공짜면 체크해요.",
                                  "Fold weak starting hands when they cost chips. Check when it's free.")
        case .strong, .topPair: language.text("탑 페어 이상이면 벳하거나 레이즈해서 팟을 키워요.",
                                              "With top pair or better, bet or raise to build the pot.")
        case .weakPair: language.text("약한 페어는 체크하고, 작은 벳만 콜해요.",
                                      "Check a weak pair. Call only small bets.")
        case .draw: language.text("이 차트는 가격이 낮을 때만 드로우로 콜해요. 완성 확률은 도움되는 카드에 따라 달라요.",
                                  "This chart calls with draws only at a low price. Your chances depend on which cards help.")
        case .air: language.text("아무것도 없으면 체크하거나 포기해요.", "With nothing, check or fold.")
        }
    }

    /// The learner's own choice, as its button put it.
    static func choice(_ step: PracticeCoachStep, language: LearningLanguage) -> String {
        switch step.action {
        case .fold: language.text("폴드", "Fold")
        case .check: language.text("체크", "Check")
        case .call: language.text("콜 \(step.chips)칩", "Call \(step.chips)")
        case .raise(let total): step.facts.toCall == 0 && step.street != .preflop
            ? language.text("벳 \(step.chips)칩", "Bet \(step.chips)")
            : language.text("\(total)칩까지 레이즈", "Raise to \(total)")
        }
    }

    static func verdict(_ verdict: PracticeCoachStep.Verdict, language: LearningLanguage) -> String {
        switch verdict {
        case .good: language.text("초보자 차트와 같은 선택이에요.", "Good: matches the chart.")
        case .fine: language.text("초보자 차트도 괜찮다고 보는 선택이에요.", "Fine: the chart accepts this choice.")
        case .risky: language.text("초보자 차트는 다른 선택을 권해요.", "Risky: the chart suggests another choice.")
        }
    }

    /// What a call had to win on average, in the hint's own words.
    static func breakEven(_ facts: PracticeDecisionFacts, language: LearningLanguage) -> String {
        let share = potShare(callCost: facts.netCallCost, pot: facts.potAfterCall, in: language)
        // "1/4" is read 사분의 일, so it takes 이에요 where a percentage takes 예요.
        let korean = share.contains("/") ? share + "이에요." : KO.copula(share)
        return facts.hasPendingOpponentCall
            ? language.text("다른 상대가 콜하지 않으면 본전에 필요한 몫은 \(korean)",
                            "If no other player calls, the break-even share is \(share).")
            : language.text("본전에 필요한 몫은 \(korean)", "The break-even share is \(share).")
    }

    /// What a seat did, in the table's own words. A plus sign is kept for chips won.
    static func event(_ event: PracticeEvent, language: LearningLanguage) -> String {
        let chips = event.chips
        if case .raise(let total) = event.action, event.label == "raise" {
            return language.text("\(total)칩까지 레이즈", "Raised to \(total)")
        }
        return switch event.label {
        case "small blind": language.text("스몰 블라인드 \(chips)칩", "Small blind \(chips)")
        case "big blind": language.text("빅 블라인드 \(chips)칩", "Big blind \(chips)")
        case "fold": language.text("폴드", "Folded")
        case "check": language.text("체크", "Checked")
        case "call": language.text("콜 \(chips)칩", "Called \(chips)")
        default: language.text("벳 \(chips)칩", "Bet \(chips)")
        }
    }

    static func street(_ street: PracticeStreet, language: LearningLanguage) -> String {
        switch street {
        case .preflop: language.text("프리플랍", "Preflop")
        case .flop: language.text("플랍", "Flop")
        case .turn: language.text("턴", "Turn")
        case .river, .finished: language.text("리버", "River")
        }
    }
}

// MARK: - Help panel

/// Hand history and the table guide, opened from the game menu.
private struct FreeTableInfoSheet: View {
    enum Content { case history, guide }
    @Environment(\.learningLanguage) private var language
    let content: Content
    let table: PracticeTableState
    let shownSteps: Int
    @Binding var revealFolded: Bool
    var guideRequestedAt: TimeInterval? = nil
    let onClose: () -> Void

    private var frame: PracticeTableFrame { table.frame(after: shownSteps) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(content == .history ? language.text("핸드 기록", "Hand history")
                                             : language.text("테이블 보는 법", "How to read the table"))
                        .font(GT.title(26)).foregroundStyle(GT.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    #if DEBUG
                        .accessibilityIdentifier(guideRequestedAt.map { "free-guide-timing-\($0)" } ?? "free-info-title")
                    #endif
                    switch content {
                    case .history: hand
                    case .guide:
                        rules
                        PrimaryCTAButton(title: language.text("테이블로 가기", "Go to the table"), action: onClose)
                            .accessibilityIdentifier("play-table-guide-close")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .gtContentEdge()
            }
            .accessibilityIdentifier("free-info-content")
            .background(FeltBackground())
            .gtChrome(leading: { ChromeButton.close(onClose).accessibilityIdentifier("free-info-close") })
            .gtSheetSurface()
        }
        .accessibilityIdentifier(content == .history ? "free-history-sheet" : "play-table-guide-sheet")
    }

    private func panel<C: View>(_ label: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionLabel(text: label, onDark: false)
            content()
        }
        .font(GT.body(15)).foregroundStyle(GT.ink)
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .gtPanel()
    }

    // MARK: This hand

    @ViewBuilder private var hand: some View {
        let visibleIndices = table.replaySteps.prefix(shownSteps).compactMap { step -> Int? in
            if case let .action(index) = step { return index }; return nil
        }
        let events = visibleIndices.map { table.events[$0] }
        let review = frame.settled ? table.review : nil
        // Once the hand is over, the learner's own choices come first and the log is the reference.
        if review != nil, !FreeTableDecisionSnapshot.rows(table: table).isEmpty {
            FreeTableDecisionReview(table: table)
        }
        panel(language.text("행동 순서", "Action history")) {
            ForEach(Array(Dictionary(grouping: events.indices, by: { events[$0].street })
                .sorted { order($0.key) < order($1.key) }), id: \.key) { street, indices in
                Text(FreeTableWords.street(street, language: language)).font(GT.semibold(14))
                    .padding(.top, 4)
                ForEach(indices, id: \.self) { index in
                    let event = events[index]
                    let words = FreeTableWords.event(event, language: language)
                    let allIn = table.isAllIn(eventAt: visibleIndices[index]) ? language.text(" (올인)", " (all in)") : ""
                    Text("\(seatName(event.seat)) · \(words)\(allIn)")
                        .font(GT.body(14))
                }
            }
        }
        .accessibilityIdentifier("free-table-history")
        ForEach(table.computerSeats.filter { !table.isStyleHidden(seat: $0.seat) }, id: \.seat) { entry in
            VStack(alignment: .leading, spacing: 4) {
                Text(seatName(entry.seat)).font(GT.semibold(15))
                Text(entry.style.beginnerDescription(in: language)).font(GT.body(14))
            }.foregroundStyle(GT.ink)
        }
        if let review {
            VStack(alignment: .leading, spacing: GT.Space.compact) {
                SectionLabel(text: language.text("칩 이동", "Chip movement"), onDark: false)
                Text(language.text("이겼다고 꼭 좋은 결정은 아니에요. 여기서는 칩이 실제로 어떻게 움직였는지만 확인해요.",
                                   "A win doesn't mean a good decision. This shows only where the chips went."))
                    .font(GT.body(14)).foregroundStyle(GT.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                // Cards lie on the felt here too (D86); the words around them stay on paper.
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(0..<table.seatCount, id: \.self) { seat in
                        if seat > 0 { FeltRule() }
                        seatReview(seat, review: review)
                    }
                }
                .padding(.vertical, TableSurface.rail)
                .background { TableFeltSurface() }
                if review.refunds.contains(where: { $0 > 0 }) {
                    Text(language.text("반환은 아무도 콜하지 않은 칩이에요. 팟에 들어가지 않고 낸 사람에게 돌아가요.",
                                       "Returned chips are bets nobody matched. They go back to the bettor, not the pot."))
                        .font(GT.body(13)).foregroundStyle(GT.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("free-table-refund-note")
                }
            }
            Toggle(language.text("폴드한 상대 카드도 보기", "Show folded opponents' cards"), isOn: $revealFolded)
                .accessibilityIdentifier("free-review-folded")
                .font(GT.body(14)).foregroundStyle(GT.ink)
            Text(language.text("상대 카드는 플레이할 때 알 수 없었던 정보예요.",
                               "Opponent cards were not available to you while playing."))
                .font(GT.body(12)).foregroundStyle(GT.inkSecondary)
        }
    }

    private func order(_ street: PracticeStreet) -> Int {
        switch street {
        case .preflop: 0
        case .flop: 1
        case .turn: 2
        case .river: 3
        case .finished: 4
        }
    }

    private func seatReview(_ seat: Int, review: PracticeTableReview) -> some View {
        let hole = review.holeCards[seat]
        let dealt = hole.count == 2
        let shown = dealt && (seat == 0 || revealFolded
            || (FreeTableView.wentToShowdown(review) && review.pots.contains { $0.eligibleSeats.contains(seat) }))
        return VStack(alignment: .leading, spacing: 5) {
            Text(seatName(seat)).font(GT.semibold(15))
            if !dealt {
                Text(language.text("탈락", "Out")).font(GT.body(14)).foregroundStyle(GT.onTableSecondary)
            } else {
                Text(review.refunds[seat] > 0
                 ? language.text("낸 칩 \(review.contributions[seat]) · 반환 \(review.refunds[seat]) · 받은 팟 \(review.payouts[seat])",
                                 "Paid \(review.contributions[seat]) · Returned \(review.refunds[seat]) · Won \(review.payouts[seat])")
                 : language.text("낸 칩 \(review.contributions[seat]) · 받은 팟 \(review.payouts[seat])",
                                 "Paid \(review.contributions[seat]) · Won \(review.payouts[seat])"))
                    .font(GT.body(14)).monospacedDigit().foregroundStyle(GT.onTableSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if shown {
                HStack(spacing: 5) {
                    ForEach(hole.highCardFirst, id: \.self) { raw in
                        if let card = Card(raw) { PlayingCardView(card: card, size: 44) }
                    }
                }
                if review.board.count == 5,
                   let cards = Card.parse((review.board + hole).joined()), cards.count == 7 {
                    Text(DrillTerms.hand(bestHand(cards), in: language)).font(GT.semibold(14))
                    HStack(spacing: 4) {
                        ForEach(bestFiveCards(cards), id: \.self) { PlayingCardView(card: $0, size: 34) }
                    }
                    .accessibilityLabel(language.text("끝난 보드에서 만든 가장 좋은 다섯 장", "Best five cards on the final board"))
                }
            }
        }
        .foregroundStyle(GT.onTable)
        .padding(.horizontal, GT.Space.card).padding(.vertical, 11)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func seatName(_ seat: Int) -> String {
        guard !table.isStyleHidden(seat: seat),
              let style = table.computerSeats.first(where: { $0.seat == seat })?.style else {
            return FreeTableWords.seatName(seat, language: language)
        }
        return "\(FreeTableWords.seatName(seat, language: language)) · \(style.beginnerTitle(in: language))"
    }

    // MARK: Help

    @ViewBuilder private var rules: some View {
        PlayTableGuideList()
        DisclosureGroup {
            FreeTablePolicyDetails(table: table).padding(.top, 12)
        } label: {
            Text(language.text("컴퓨터 선택", "Computer choices"))
                .accessibilityIdentifier("free-table-policy-toggle")
        }
        .font(GT.semibold(15)).foregroundStyle(GT.ink)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("free-table-policy")
    }
}

/// How the computers pick, one block per computer actually at the table.
private struct FreeTablePolicyDetails: View {
    @Environment(\.learningLanguage) private var language
    let table: PracticeTableState

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(language.text("규칙 \(table.storedRulesVersion) · 상대 정책 \(table.storedPolicyVersion)",
                               "Rules \(table.storedRulesVersion) · Bot policy \(table.storedPolicyVersion)"))
            if table.computerSeats.contains(where: { table.isStyleHidden(seat: $0.seat) }) {
                Text(language.text("숨겨 둔 스타일은 테이블에서 그 자리를 누르면 여기에도 나타나요.",
                                   "A hidden style appears here once you tap its seat at the table."))
                    .foregroundStyle(GT.inkSecondary)
            }
            ForEach(table.computerSeats.filter { !table.isStyleHidden(seat: $0.seat) }, id: \.seat) { entry in
                let style = entry.style
                Text("\(FreeTableWords.seatName(entry.seat, language: language)): \(style.beginnerTitle(in: language))")
                    .font(GT.semibold(16))
                Text(language.text("처음 들어오는 패: Chen 점수 상위 \(Int(style.vpip))%, 올리는 패: 상위 \(Int(style.pfr))%",
                                   "Hands played: top \(Int(style.vpip))% by Chen score; hands raised: top \(Int(style.pfr))%"))
                if style == .casual {
                    Text(language.text("공용 카드가 나온 뒤에는 탑 페어 이상이면 팟의 절반을 걸어요. 아무것도 없을 때도 일곱 번에 한 번쯤은 같은 금액을 걸어요(블러프). 페어나 드로우가 있으면 콜하고, 아무것도 없으면 대부분 포기해요. 이 선택은 자기 카드와 공개된 정보, 그리고 테이블마다 정해진 주사위 값으로만 정해져요.",
                                       "Once shared cards are out, it bets half the pot with top pair or better, and about one time in seven with nothing (a bluff). It calls with a pair or draw and mostly folds with nothing. It decides from only its cards, public information and a dice roll fixed per table."))
                }
                ForEach(style == .casual ? [] : MadeHand.allCases, id: \.self) { bucket in
                    let policy = style.postflop
                    VStack(alignment: .leading, spacing: 4) {
                        Text(DrillTerms.madeHand(bucket, in: language)).font(GT.semibold(14))
                        Text(language.text("벳이 없으면: ", "With no bet: ")
                             + (policy.opens(with: bucket) ? language.text("최소 벳", "minimum bet") : language.text("체크", "check")))
                        Text(language.text("상대가 걸면: ", "Facing a bet: ") + responseName(policy.response(toBetWith: bucket)))
                    }.padding(.vertical, 5)
                }
                Divider()
            }
            Text(language.text("공용 카드 전에는 Chen 점수가 높은 순서로 패를 골라요. 이후에는 공개된 족보별 행동 규칙을 따라, ‘\(Archetype.casual.beginnerTitle(in: language))’ 스타일이 아니면 최소 금액으로 벳하거나 올려요. 자기 카드와 공개된 정보만 보고 골라요. 최적 전략이라는 뜻은 아니에요.", "Preflop, bots pick hands by Chen score. Later they follow published hand-type rules and, unless \(Archetype.casual.beginnerTitle(in: language)), bet or raise the minimum. They see only their cards and public information. This isn't optimal play."))
            GlossaryChip(term: "시작 패 점수 (Chen)").accessibilityIdentifier("free-policy-chen-glossary")
            Text(language.text("D는 딜러 버튼이에요. 세 명 이상이면 버튼 다음 두 사람이 1칩과 2칩을 먼저 내요. 두 명이면 버튼이 1칩을 먼저 내고 프리플랍에서 먼저 행동해요.",
                               "D is the dealer button. With three or more players, the next two players post 1 and 2 chips. With two players, the dealer posts 1 chip and acts first preflop."))
            if table.usesKnockouts {
                Text(language.text("빅 블라인드는 칩이 남은 다음 자리로 이동해요. 탈락 직후에는 딜러 버튼이 같은 자리에 남을 수 있어요.",
                                   "The big blind moves to the next seat with chips. After a knockout, the dealer button may stay in place."))
            } else {
                Text(language.text("매 핸드 버튼이 이동해요.", "The button moves after each hand."))
            }
            Text(language.text("컴퓨터는 각 베팅 라운드에 벳하거나 올리는 행동을 한 번만 해요. 그 뒤에는 콜하거나 체크해요. 사람의 벳 횟수를 제한하는 규칙은 아니에요.", "Each computer bets or raises at most once per betting round. After that, it calls or checks. This is a bot policy, not a limit on your raises."))
        }
        .font(GT.body(14)).foregroundStyle(GT.ink)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func responseName(_ response: PostflopPolicy.FacingBetResponse) -> String {
        switch response {
        case .fold: language.text("폴드", "fold")
        case .call: language.text("콜", "call")
        case .raise: language.text("최소 금액으로 올리기. 올릴 수 없으면 콜", "minimum raise; call if raising is not allowed")
        }
    }
}

/// The raise title on its own row. Its metric is read under the table-part cap, so the
/// title's ink still starts where the dock title's did.
private struct FreeRaiseRowTitle<Title: View>: View {
    @Environment(\.learningLanguage) private var language
    @ScaledMetric(relativeTo: .title2) private var raiseTitleMetric = 24
    let title: Title
    let frontInkTop: CGFloat

    var body: some View {
        title.offset(y: frontInkTop - GT.TextRole.title(24).inkLeading(in: language) * raiseTitleMetric / 24)
    }
}

struct FreeRaisePresentation {
    struct Preset: Equatable {
        let korean: String
        let english: String
        let amount: Int
    }
    let street: PracticeStreet
    let minimum: Int
    let maximum: Int
    let committed: Int
    let currentBet: Int
    let pot: Int
    let toCall: Int

    init(street: PracticeStreet, minimum: Int, maximum: Int, committed: Int,
         currentBet: Int, pot: Int, toCall: Int) {
        self.street = street; self.minimum = minimum; self.maximum = maximum
        self.committed = committed; self.currentBet = currentBet; self.pot = pot; self.toCall = toCall
    }

    init(table: PracticeTableState) {
        let me = table.seats[0]
        self.init(street: table.street,
                  minimum: table.legalActions.compactMap { if case let .raise(to: value) = $0 { value } else { nil } }.first ?? 0,
                  maximum: me.stack + me.streetCommitted, committed: me.streetCommitted,
                  currentBet: me.streetCommitted + table.amountToCall, pot: table.pot, toCall: table.amountToCall)
    }

    var isBet: Bool { street != .preflop && currentBet == 0 }

    var presets: [Preset] {
        let allIn = Preset(korean: "올인", english: "All in", amount: maximum)
        if street == .preflop, currentBet <= 2 {
            return [2.0, 2.5, 3.0, 4.0].map { factor in
                let number = factor == factor.rounded() ? "\(Int(factor))" : "2.5"
                return Preset(korean: "\(number)배", english: "\(number)×", amount: rounded(factor * 2))
            } + [allIn]
        }
        if street == .preflop {
            return [2.5, 3.0, 4.0].map { factor in
                let number = factor == factor.rounded() ? "\(Int(factor))" : "2.5"
                return Preset(korean: "\(number)배", english: "\(number)×", amount: rounded(factor * Double(currentBet)))
            } + [Preset(korean: "팟", english: "Pot", amount: potTarget(1)), allIn]
        }
        return [Preset(korean: "⅓", english: "⅓", amount: potTarget(1.0 / 3)),
                Preset(korean: "½", english: "½", amount: potTarget(0.5)),
                Preset(korean: "¾", english: "¾", amount: potTarget(0.75)),
                Preset(korean: "팟", english: "Pot", amount: potTarget(1)), allIn]
    }

    func title(amount: Int, language: LearningLanguage) -> String {
        isBet ? language.text("\(amount)칩 벳", "Bet \(amount)")
            : language.text("\(amount)칩까지 레이즈", "Raise to \(amount)")
    }

    func context(amount: Int, language: LearningLanguage) -> String {
        let cost = max(0, amount - committed)
        if street == .preflop {
            // Say what the multiple is a multiple of, in chips.
            let base = currentBet <= 2 ? 2 : currentBet
            let ratio = Double(amount) / Double(base)
            let value = ratio == ratio.rounded() ? "\(Int(ratio))" : String(format: "%.1f", ratio)
            return currentBet <= 2
                ? language.text("내 칩에서 \(cost)칩 · 빅 블라인드(2칩)의 \(value)배",
                                "\(cost) from your chips · \(value)× the big blind (2)")
                : language.text("내 칩에서 \(cost)칩 · 앞 벳 \(base)칩의 \(value)배",
                                "\(cost) from your chips · \(value)× the bet of \(base)")
        }
        let denominator = isBet ? pot : pot + toCall
        let percent = denominator > 0 ? rounded(Double(amount - currentBet) * 100 / Double(denominator)) : 0
        return language.text("내 칩에서 \(cost)칩 · 팟의 \(percent)%", "\(cost) from your chips · \(percent)% of pot")
    }

    private func potTarget(_ fraction: Double) -> Int {
        let increment = rounded(fraction * Double(isBet ? pot : pot + toCall))
        let addition = currentBet.addingReportingOverflow(increment)
        return addition.overflow ? Int.max : addition.partialValue
    }

    private func rounded(_ value: Double) -> Int {
        guard value < Double(Int.max) else { return Int.max }
        return max(0, Int(value.rounded()))
    }
}

extension Array where Element == String {
    /// Hole cards in reading order, higher card first, as lessons and guides show them.
    /// The table state keeps the dealt order.
    var highCardFirst: [String] {
        sorted { a, b in
            guard let x = Card(a), let y = Card(b) else { return false }
            return BeatScript.byRank(x, y)
        }
    }
}
