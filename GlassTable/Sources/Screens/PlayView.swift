import SwiftUI
import GlassTableDrills
import GlassTableEngine

struct PlayView: View {
    @Environment(ProgressionModel.self) private var model
    @Environment(\.learningLanguage) private var language
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// Play is the open tab and no lesson or notice covers it.
    let isInFront: Bool
    /// Set by the opening guide: deal a quick game as soon as Play is on screen.
    @Binding var startsQuickGame: Bool
    let onResumeReview: (CourseReviewScope) -> Void
    @State private var failure = false
    @State private var epoch: UUID?
    @State private var showSetup = false
    /// The game length setup opens with: the row that was tapped.
    @State private var setupQuick = true
    @State private var setupTable: PracticeTableState?
    /// D75: only "New game" and the open game's own new-table action carry the game over.
    @State private var setupPrefills = true
    @State private var returnToTableAfterSetup = false
    @State private var showStyles = false
    @State private var showGraded = false
    @State private var showTable = false
    @State private var archiveDestination: ArchiveDestination?
    /// A table just dealt from setup replays its blinds and the computers' first moves.
    @State private var replayFromStart = false
    /// The table's New game action opens setup after the cover closes.
    @State private var setupAfterTable = false
    @Environment(RatingMoment.self) private var ratingMoment: RatingMoment?
    /// The newest finished game when the table opened, to notice one finished in this visit.
    @State private var lastGameBeforeTable: String?

    private enum ArchiveDestination: Identifiable {
        case history
        case finished(QuickPlaySession)
        case resume(ReplayReturnPoint, PracticeTableState)

        var id: String {
            switch self {
            case .history: "history"
            case .finished(let session): session.id
            case .resume(let point, _): "resume-\(point.sessionID)-\(point.handID)"
            }
        }
    }

    var body: some View {
        Group {
            #if DEBUG
            if ProcessInfo.processInfo.environment["GT_DEMO_TABLE"] != nil { TableView() }
            else if ProcessInfo.processInfo.environment["GT_DEMO_PLAY_SETUP"] != nil {
                TableSetupView(epoch: model.epoch)
            }
            else { playContent }
            #else
            playContent
            #endif
        }
    }

    private var stacks: Bool { dynamicTypeSize.isAccessibilitySize }
    private func savedHand(at point: ReplayReturnPoint) -> PracticeTableState? {
        savedGames.first { $0.id == point.sessionID }?.hands.first { $0.handID == point.handID }
    }
    private var savedGames: [QuickPlaySession] { model.state.quickPlaySessions.filter { !$0.hands.isEmpty } }
    private var finishedGames: [QuickPlaySession] { savedGames.filter { $0.endReason == .completed } }

    private func replayReturnDetail(at point: ReplayReturnPoint) -> String {
        let endedGames = savedGames.filter { $0.endReason != nil }
        if model.state.unfinishedReplayReview != nil,
           endedGames.count == ProgressState.quickPlayCompletedSessionCap,
           endedGames.first?.id == point.sessionID {
            return language.text("이 문제를 마치기 전에 끝난 빠른 게임이 기록에 추가되면, 이 게임을 제외한 가장 오래된 기록이 지워져요.",
                                 "Until you finish this question, each quick game added to History removes the oldest one, but not this game.")
        }
        return language.text("연습 문제를 풀기 전에 보던 장면이에요.", "The step you left for a practice question.")
    }

    /// Saved replay and table entries share Continue, ahead of new games and the archive.
    private var playContent: some View {
        let table = model.state.tableState
        let point = model.state.replayReturn
        let hand = point.flatMap { savedHand(at: $0) }
        let unfinishedReview = model.state.unfinishedReplayReview
        let hasTableToResume = table?.isGameOver == false
        let hasReplayToResume = hand != nil || unfinishedReview != nil
        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(language.text("플레이", "Play")).font(GT.title(30))
                    .foregroundStyle(GT.onFelt)
                    .accessibilityAddTraits(.isHeader)
                if hasReplayToResume || hasTableToResume {
                    sectionHeader(language.text("이어하기", "Continue"))
                }
                if let point, let hand {
                    row(title: language.text("리플레이로 돌아가기", "Return to the replay"),
                        detail: replayReturnDetail(at: point),
                        id: "play-replay-return", featured: true, open: {
                            guard model.prepareFreePlayReview(handID: hand.handID, expectedEpoch: epoch ?? model.epoch)
                            else { return }
                            archiveDestination = .resume(point, hand)
                        }) {
                        PlayGlyph(kind: .review)
                    }
                } else if let review = unfinishedReview {
                    row(title: language.text("연습 문제 이어서 풀기", "Resume practice question"),
                        detail: language.text("저장한 문제를 이어서 풀어요.", "Finish the question you saved."),
                        id: "play-replay-resume-review", featured: true, open: { onResumeReview(review.scope) }) {
                        PlayGlyph(kind: .review)
                    }
                }
                if let table {
                    if table.isGameOver { finishedCard(table).padding(.top, GT.Space.related) }
                    else {
                        continueRow(table, emphasized: !hasReplayToResume)
                    }
                }
                if let table, !table.isGameOver {
                    sectionHeader(language.text("새 테이블 시작", "Start a new table"))
                    row(title: language.text("새 테이블 만들기", "Set up a new table"),
                        detail: language.text("지금 하던 게임은 새 테이블을 시작하기 전까지 그대로 남아 있어요.",
                                              "Your current game stays available until the new table starts."),
                        id: "play-new-setup", open: { startNewTable(quick: table.handLimit != nil) }) {
                        PlayGlyph(kind: .quick)
                    }
                    .disabled(model.saveError != nil)
                } else {
                    quickStartBlock(showPreview: table == nil)
                    sectionHeader(table?.isGameOver == true ? language.text("새 테이블 시작", "Start a new table")
                                                           : language.text("다른 방법", "Other ways to play"))
                    row(title: language.text("긴 테이블", "Long table"),
                        detail: language.text("각자 100칩. 그만할 때까지 계속해요. 여기서는 선택을 채점하지 않아요.",
                                              "100 chips each. Play until you stop. Choices aren't graded."),
                        id: "play-long", open: { startNewTable(quick: false, prefills: false) }) { PlayGlyph(kind: .long) }
                        .disabled(model.saveError != nil)
                }
                row(title: language.text("1:1 채점 연습", "Graded 1:1 practice"),
                    detail: language.text("선택할 때마다 바로 평가를 받아요. 기록은 레슨 진도와 따로 남아요.",
                                          "Get feedback on each choice. Kept apart from lesson progress."),
                    id: "play-graded", open: { showGraded = true }) { PlayGlyph(kind: .graded) }
                if !savedGames.isEmpty {
                    sectionHeader(language.text("돌아보기", "Look back"))
                    row(title: language.text("게임 돌아보기", "Game review"),
                        detail: language.text("저장된 게임 \(savedGames.count)개. 어느 핸드든 선택 하나씩 다시 봐요.",
                                              "\(savedGames.count) saved \(savedGames.count == 1 ? "game" : "games"). Replay any hand, one choice at a time."),
                        id: "play-quick-history", open: { archiveDestination = .history }) { PlayGlyph(kind: .review) }
                }
                styleLink
            }
            .padding(GT.Space.edge)
        }
        .background(FeltBackground())
        // Page ground behind the status bar, so nothing scrolls under the clock bare.
        .safeAreaInset(edge: .top, spacing: 0) {
            GT.felt.frame(height: 0).ignoresSafeArea(edges: .top)
        }
        .gtTabBarClearance()
        .navigationDestination(isPresented: $showSetup) {
            TableSetupView(epoch: epoch ?? model.epoch, quick: setupQuick, replacing: setupTable,
                           prefills: setupPrefills, returnsToTable: returnToTableAfterSetup) {
                returnToTableAfterSetup = false
                var instant = Transaction()
                instant.disablesAnimations = true
                withTransaction(instant) { showSetup = false }
                replayFromStart = true
                showTable = true
            }
        }
        .navigationDestination(isPresented: $showGraded) { TableView() }
        .modifier(AsksForRating(atRest: isInFront && !showTable && !showSetup && !showGraded && !showStyles
                                && archiveDestination == nil))
        .onChange(of: showTable) { _, open in
            if open { lastGameBeforeTable = finishedGames.last?.id }
        }
        .fullScreenCover(isPresented: $showTable, onDismiss: {
            replayFromStart = false
            ratingMoment?.finished(quickGames: savedGames, newerThan: lastGameBeforeTable)
            if setupAfterTable {
                setupAfterTable = false
                returnToTableAfterSetup = model.state.tableState?.isGameOver == false
                startNewTable(quick: model.state.tableState?.handLimit != nil)
            }
        }) {
            FreeTableView(epoch: epoch ?? model.epoch, replayFromStart: replayFromStart,
                          onClose: { showTable = false },
                          onNewTable: { setupAfterTable = true; showTable = false })
        }
        .onChange(of: showSetup) { _, presented in
            if !presented && returnToTableAfterSetup {
                returnToTableAfterSetup = false
                showTable = model.state.tableState != nil
            }
        }
        .fullScreenCover(item: $archiveDestination) { destination in
            switch destination {
            case .resume(let point, let hand):
                FreeTableHandCoachView(table: hand, sessionID: point.sessionID, startPage: point.page) {
                    archiveDestination = nil
                }
            case .history:
                QuickPlayArchiveView(sessions: savedGames, epoch: epoch ?? model.epoch) { archiveDestination = nil }
            case .finished(let session):
                QuickPlayArchiveView(sessions: [session], epoch: epoch ?? model.epoch) { archiveDestination = nil }
            }
        }
        .sheet(isPresented: $showStyles) { StyleGuideView { showStyles = false } }
        .modifier(ProgressSaveNotice())
        .task(id: startsQuickGame) {
            guard startsQuickGame else { return }
            startsQuickGame = false
            // A game already open stays as it is.
            if model.state.tableState?.isGameOver == false { showTable = true } else { quickStart() }
        }
        .onAppear {
            if epoch == nil { epoch = model.epoch }
            if let point = model.state.replayReturn, savedHand(at: point) == nil {
                _ = model.saveReplayReturn(nil, expectedEpoch: model.epoch)
            }
            #if DEBUG
            let demo = ProcessInfo.processInfo.environment
            if let route = demo["GT_DEMO_REPLAY_BRIDGE"],
               demo["GT_TEST_STORE_ID"].flatMap(UUID.init(uuidString:)) != nil, !Self.demoTableOpened {
                Self.demoTableOpened = true
                openReplayDemo(route)
            }
            // A quick game left open, after this many hands, at the next one that waits on the learner.
            if let hands = ProcessInfo.processInfo.environment["GT_DEMO_PLAY_OPEN"].flatMap(Int.init),
               ProcessInfo.processInfo.environment["GT_TEST_STORE_ID"].flatMap(UUID.init(uuidString:)) != nil,
               !Self.demoTableOpened {
                Self.demoTableOpened = true
                configureQuickReview(stopAtHand: hands)
            }
            // A quick game played to its end: Play shows the finished card with "New game".
            // "review" also opens the game review.
            if let finished = ProcessInfo.processInfo.environment["GT_DEMO_PLAY_FINISHED"],
               ProcessInfo.processInfo.environment["GT_TEST_STORE_ID"].flatMap(UUID.init(uuidString:)) != nil,
               !Self.demoTableOpened {
                Self.demoTableOpened = true
                configureQuickReview()
                if finished == "review" { archiveDestination = .history }
            }
            if ProcessInfo.processInfo.environment["GT_DEMO_PRACTICE"] != nil {
                if ProcessInfo.processInfo.environment["GT_DEMO_QUICK_REVIEW"] == "1",
                   ProcessInfo.processInfo.environment["GT_TEST_STORE_ID"].flatMap(UUID.init(uuidString:)) != nil {
                    configureQuickReview()
                }
                if model.state.tableState == nil {
                    let environment = ProcessInfo.processInfo.environment
                    let questFixture = environment["GT_TEST_STORE_ID"].flatMap(UUID.init(uuidString:)) == nil
                        ? nil : environment["GT_TEST_FREE_PLAY_REVIEW"]
                    if questFixture == "winner" || questFixture == "quick" {
                        let quick = questFixture == "quick"
                        perform {
                            try model.startTable(seed: quick ? 97 : 0, styles: quick ? [.tag] : [.station],
                                                 startingStack: quick ? 40 : nil, handLimit: quick ? 10 : nil,
                                                 expectedEpoch: model.epoch)
                        }
                    } else {
                        let players = environment["GT_DEMO_PLAYERS"].flatMap(Int.init) ?? 4
                        let styles = Array([Archetype.tag, .station, .lag].prefix(max(1, min(3, players - 1))))
                        let hidden = environment["GT_DEMO_HIDDEN_STYLES"] != nil
                        perform {
                            try model.startTable(seed: 97, styles: styles,
                                                 startingStack: hidden ? TableSetupView.quickStack : nil,
                                                 handLimit: hidden ? TableSetupView.quickHands : nil,
                                                 hidingStyles: hidden, expectedEpoch: model.epoch)
                        }
                    }
                }
                showTable = model.state.tableState != nil
            }
            #endif
        }
        .onChange(of: model.epoch) { _, value in
            archiveDestination = nil
            epoch = value
        }
        .alert(language.text("테이블을 시작하지 못했어요", "Couldn't start the table"), isPresented: $failure) {
            Button(language.text("확인", "OK"), role: .cancel) {}
        }
    }

    #if DEBUG
    /// Once per launch, so a table the test ends is not dealt again when Play reappears.
    private static var demoTableOpened = false

    private func openReplayDemo(_ route: String) {
        configureQuickReview()
        guard let session = savedGames.last else { return }
        if route == "showdown" { _ = model.beginUnitBDemo(at: nil, expectedEpoch: model.epoch) }
        for hand in session.hands {
            let steps = PracticeHandCoach.steps(for: hand)
            let page: Int?
            if route == "showdown" {
                page = hand.review?.bestFiveShowdownPair == nil ? nil : steps.count
            } else {
                page = steps.indices.first { $0 > 0 && steps[$0].facts.toCall > 0 }
            }
            guard let page else { continue }
            let point = ReplayReturnPoint(sessionID: session.id, handID: hand.handID, page: page)
            if route == "without-return" {
                _ = model.beginCourseReview(.replay(.d5), expectedEpoch: model.epoch, seed: 41)
                return
            }
            guard model.saveReplayReturn(point, expectedEpoch: model.epoch) else { return }
            if route != "return" { archiveDestination = .resume(point, hand) }
            return
        }
    }

    private func configureQuickReview(stopAtHand: Int? = nil) {
        // GT_DEMO_BRIDGE=1: the call-price lesson is studied, so replays offer its question.
        if ProcessInfo.processInfo.environment["GT_DEMO_BRIDGE"] == "1" {
            _ = model.finishTableUnitDemo(.chips, expectedEpoch: model.epoch)
        }
        do {
            if model.state.tableState == nil {
                let players = ProcessInfo.processInfo.environment["GT_DEMO_PLAYERS"].flatMap(Int.init) ?? 4
                guard try model.startTable(seed: 97,
                    styles: Array([Archetype.tag, .station, .lag].prefix(max(1, min(3, players - 1)))),
                    startingStack: 40, handLimit: 10, expectedEpoch: model.epoch) else { return }
            }
            for _ in 0..<200 {
                guard let table = model.state.tableState, !table.isGameOver else { return }
                if let stopAtHand, table.handNumber >= stopAtHand, table.review == nil { return }
                let saved: Bool
                if table.review != nil {
                    saved = try model.nextTableHand(handID: UUID().uuidString, after: table.handID,
                        expectedEpoch: model.epoch)
                } else {
                    saved = try model.applyTableAction(table.legalActions.contains(.check) ? .check : .call,
                        actionID: UUID().uuidString, handID: table.handID, expectedEpoch: model.epoch)
                }
                guard saved else { return }
            }
        } catch { failure = true }
    }
    #endif

    // MARK: Rows

    /// The open table, marked like Learn's open lesson: its own cards and hand count.
    private func continueRow(_ table: PracticeTableState, emphasized: Bool) -> some View {
        let remaining = table.remainingPlayers(settled: table.street == .finished)
        let players = remaining == table.seatCount
            ? language.text("\(remaining)명", "\(remaining) players")
            : language.text("\(remaining)명 남음", "\(DrillTerms.count(remaining, " players")) left")
        let title = table.handLimit == nil
            ? language.text("긴 테이블 · \(players)", "Long table · \(players)")
            : language.text("빠른 게임 · \(players)", "Quick game · \(players)")
        let hand = table.handNumber + 1
        let detail = table.handLimit.map {
            language.text("\($0)핸드 중 \(hand)번째예요.", "Hand \(hand) of \($0).")
        } ?? language.text("지금 \(hand)번째 핸드예요.", "You're on hand \(hand).")
        // Between hands the last hand's cards are no longer in play, so backs stand in.
        let hole = table.street == .finished ? [] : table.learnerHole.compactMap(Card.init)
        let cards = hole.count == 2
            ? language.text("내 카드 ", "Your cards: ") + hole.map { $0.spoken(in: language) }.joined(separator: ", ")
            : nil
        return row(title: title, detail: detail, id: "play-continue", spoken: cards, marked: emphasized,
                   open: { showTable = true }) {
            PlayGlyph(kind: .open(hole: hole, hand: hand, of: table.handLimit))
        }
        .disabled(model.saveError != nil)
    }

    private func finishedCard(_ table: PracticeTableState) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(language.text("빠른 게임 완료", "Quick game complete"))
                .font(GT.title(18)).accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("play-finished")
            Text(FreeTableWords.standing(table, language: language) + " · " + language.text(
                "\(table.handNumber + 1)핸드", table.handNumber == 0 ? "1 hand" : "\(table.handNumber + 1) hands"))
                .font(GT.body(15)).foregroundStyle(GT.inkSecondary)
            // D75: the game is over, so every hidden style is named.
            VStack(alignment: .leading, spacing: 2) {
                Text(language.text("상대 스타일", "Opponent styles"))
                    .font(GT.semibold(13)).foregroundStyle(GT.inkSecondary)
                ForEach(table.computerSeats, id: \.seat) { entry in
                    Text("\(FreeTableWords.seatName(entry.seat, language: language)): \(entry.style.beginnerTitle(in: language))")
                        .font(GT.body(14))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("play-finished-styles")
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { finishedActions }
                    .fixedSize(horizontal: true, vertical: false)
                VStack(alignment: .leading, spacing: 8) { finishedActions }
            }
            if model.freePlayQuestAwaitsAnswer(handID: table.handID) {
                Button(language.text("쇼다운 퀘스트 풀기", "Finish showdown quest")) { showTable = true }
                    .buttonStyle(GTOutlinedAction())
                    .accessibilityIdentifier("play-finished-quest")
            }
        }
        .foregroundStyle(GT.ink)
        .padding(GT.Space.card)
        .frame(maxWidth: .infinity, alignment: .leading)
        .gtPanel()
    }

    private var finishedActions: some View {
        Group {
            Button(language.text("새 게임", "New game")) {
                startNewTable(quick: model.state.tableState?.handLimit != nil)
            }
                .buttonStyle(GTOutlinedAction())
                .accessibilityIdentifier("play-finished-new-game")
                .disabled(model.saveError != nil)
            Button(language.text("게임 돌아보기", "Review game")) {
                if let session = model.state.finishedQuickPlaySession {
                    archiveDestination = .finished(session)
                }
            }
                .buttonStyle(GTOutlinedAction())
                .accessibilityIdentifier("play-finished-review")
        }
    }

    /// D75: a table to look at, one action, and a quieter way to set the table up yourself.
    private func quickStartBlock(showPreview: Bool) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if showPreview && !stacks { QuickTablePreview() }
            quickStartButton
            if showPreview && stacks { QuickTablePreview() }
            Button { startNewTable(quick: true, prefills: false) } label: {
                Text(language.text("테이블 직접 만들기", "Set up a table"))
                    .font(GT.semibold(15)).underline()
                    .foregroundStyle(GT.onFelt)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(GTPress())
            .disabled(model.saveError != nil)
            .accessibilityIdentifier("play-custom")
        }
        .padding(.top, GT.Space.related)
    }

    private var quickStartButton: some View {
        let terms = [
            language.text("각자 \(TableSetupView.quickStack)칩", "\(TableSetupView.quickStack) chips each"),
            language.text("\(TableSetupView.quickHands)핸드", "\(TableSetupView.quickHands) hands"),
            language.text("상대는 매번 달라요", "Random opponents")
        ]
        return PrimaryCTAButton(title: language.text("빠른 게임 시작", "Start a quick game"),
                         detail: terms.joined(separator: stacks ? "\n" : " · "),
                         action: quickStart)
            .disabled(model.saveError != nil)
            .accessibilityIdentifier("play-quick")
    }

    /// Three distinct random styles, 40 chips, ten hands; the styles stay hidden (D75).
    private func quickStart() {
        let current = model.state.tableState
        let styles = Archetype.randomOpponents(seed: UInt64.random(in: 0..<UInt64.max))
        do {
            if try model.startTable(seed: UInt64.random(in: 0..<UInt64.max), styles: styles,
                                    startingStack: TableSetupView.quickStack,
                                    handLimit: TableSetupView.quickHands, hidingStyles: true,
                                    replacing: current?.handID, expectedEpoch: epoch ?? model.epoch) {
                replayFromStart = true
                showTable = true
            } else if model.saveError == nil {
                failure = true
            }
        } catch { failure = true }
    }

    private func startNewTable(quick: Bool, prefills: Bool = true) {
        setupTable = model.state.tableState
        setupPrefills = prefills
        setupQuick = quick
        showSetup = true
    }

    /// A small link under the list, as on the board; table setup keeps its own.
    private var styleLink: some View {
        Button { showStyles = true } label: {
            HStack(spacing: 8) {
                Text(language.text("스타일 자세히 보기", "About the styles"))
                    .font(GT.semibold(14)).foregroundStyle(GT.onFelt)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(GT.onFeltSecondary)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .padding(.top, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(GTPress())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(language.text("스타일 자세히 보기", "About the styles"))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("play-style-guide")
    }

    // Header, row, stack and pill follow LearnView's list, so the two tabs read alike.

    private func sectionHeader(_ title: String) -> some View {
        Text(title).font(GT.title(17)).foregroundStyle(GT.onFelt)
            .accessibilityAddTraits(.isHeader)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 22).padding(.bottom, 4)
    }

    /// Picture, title and description, then a chevron; the marked row has its action
    /// instead. At the accessibility sizes everything stacks and the action spans the row.
    private func row<Glyph: View>(title: String, detail: String, id: String, spoken: String? = nil,
                                  marked: Bool = false, featured: Bool = false, open: @escaping () -> Void,
                                  @ViewBuilder glyph: () -> Glyph) -> some View {
        let leadingActivity = marked || featured
        let text = VStack(alignment: .leading, spacing: 2) {
            Text(title).font(GT.title(leadingActivity ? 18 : 15))
                .foregroundStyle(leadingActivity ? GT.onTable : GT.onFelt)
                .fixedSize(horizontal: false, vertical: true)
            Text(detail).font(GT.body(13))
                .foregroundStyle(leadingActivity ? GT.onTableSecondary : GT.onFeltSecondary)
                .lineSpacing(GT.Typography.bodyLineSpacing)
                .fixedSize(horizontal: false, vertical: true)
        }
        let main = Button(action: open) {
            layoutStack(spacing: stacks ? 8 : 12) {
                glyph()
                text
                if !stacks {
                    Spacer(minLength: 0)
                    if !marked {
                        Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(leadingActivity ? GT.tableAccent : GT.onFeltSecondary)
                    }
                }
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(GTPress())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([title, detail, spoken].compactMap { $0 }.joined(separator: ", "))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier(id)

        return layoutStack(spacing: 10) {
            main
            if marked {
                let action = language.text("이어서", "Continue")
                Button(action: open) { pill(action) }
                    .buttonStyle(GTPress(raised: true))
                    .accessibilityLabel("\(action), \(title)")
                    .accessibilityIdentifier("\(id)-action")
            }
        }
        .padding(.vertical, leadingActivity ? GT.Space.related : 10)
        .padding(.horizontal, leadingActivity ? GT.Space.related : 0)
        .background {
            if leadingActivity {
                let shape = RoundedRectangle(cornerRadius: GT.Radius.panel, style: .continuous)
                shape.fill(GT.tableFelt).overlay(shape.strokeBorder(GT.tableHairline, lineWidth: 1))
            }
        }
        .padding(.vertical, leadingActivity ? GT.Space.compact : 0)
        .overlay(alignment: .bottom) {
            if !leadingActivity {
                Rectangle().fill(GT.border).frame(height: 1).padding(.leading, stacks ? 0 : 76)
            }
        }
        .accessibilityElement(children: .contain)
    }

    /// A stack across the row, or down it at the accessibility sizes.
    private func layoutStack<Content: View>(spacing: CGFloat, @ViewBuilder _ content: () -> Content) -> some View {
        let layout = stacks ? AnyLayout(VStackLayout(alignment: .leading, spacing: spacing))
                            : AnyLayout(HStackLayout(alignment: .center, spacing: spacing))
        return layout(content)
    }

    /// The marked row's filled action.
    private func pill(_ title: String) -> some View {
        let shape = RoundedRectangle(cornerRadius: GT.Radius.control, style: .continuous)
        return Text(title).font(GT.semibold(14))
            .foregroundStyle(GT.actionInk)
            .fixedSize(horizontal: !stacks, vertical: true)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 12).padding(.vertical, 7)
            .frame(maxWidth: stacks ? .infinity : nil, minHeight: 36)
            .background { shape.fill(GT.actionFill) }
            .overlay(shape.strokeBorder(GT.actionEdge, lineWidth: 1))
            .frame(minHeight: 44)
            .contentShape(Rectangle())
    }

    private func perform(_ operation: () throws -> Bool) {
        do { if try !operation(), model.saveError == nil { failure = true } }
        catch { failure = true }
    }
}

/// A small table with three hidden opponents, so the first sight of Play is a table. Its
/// seats are drawn like the ones the game opens: a name, a "?" and two face-down cards.
private struct QuickTablePreview: View {
    @Environment(\.learningLanguage) private var language
    @Environment(\.tableFelt) private var tableFelt
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) { seat(2); seat(3) }.fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 6) {
                ChipStack()
                Text(language.text("빠른 게임 · 4명", "Quick game · 4 players"))
                    .font(GT.semibold(13)).foregroundStyle(GT.onTable)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 10) { seat(1); seat(0) }.fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity)
        .background {
            RoundedRectangle(cornerRadius: GT.Radius.panel, style: .continuous)
                .fill(tableFelt.gradient())
                .overlay(RoundedRectangle(cornerRadius: GT.Radius.panel, style: .continuous)
                    .strokeBorder(tableFelt.railColor, lineWidth: 3))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(language.text("네 명이 앉는 테이블. 상대 세 명의 스타일은 숨겨져 있어요.",
                                          "A table for four. The three opponents' styles are hidden."))
    }

    private func seat(_ index: Int) -> some View {
        let hero = index == 0
        let nameRow = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 6))
        return VStack(alignment: .leading, spacing: 8) {
            nameRow {
                Text(FreeTableWords.seatName(index, language: language))
                    .font(GT.semibold(14)).foregroundStyle(hero ? Color(hex: 0x1D221F) : GT.onTable)
                    .fixedSize(horizontal: false, vertical: true)
                if !hero {
                    Text("?").font(GT.semibold(12)).foregroundStyle(GT.tableStatus)
                        .padding(.horizontal, 8).padding(.vertical, 1)
                        .overlay(Capsule().strokeBorder(GT.tableStatus.opacity(0.7), lineWidth: 1))
                }
            }
            HStack(spacing: 3) {
                PlayingCardView(card: Card(rank: 2, suit: 0), size: 34, faceDown: true)
                PlayingCardView(card: Card(rank: 2, suit: 0), size: 34, faceDown: true)
            }
            .frame(maxHeight: .infinity, alignment: .bottom)
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(hero ? Color(hex: 0xF3EDE0) : tableFelt.deepColor,
                    in: RoundedRectangle(cornerRadius: GT.Radius.control, style: .continuous))
    }
}

/// The first table explains itself once; the info button reopens it.
enum PlayTableGuide {
    private static var key: String {
        #if DEBUG
        let suffix = ProcessInfo.processInfo.environment["GT_TEST_STORE_ID"] ?? "shared"
        #else
        let suffix = "shared"
        #endif
        return "play.tableGuideSeen.v1.\(suffix)"
    }

    static var seen: Bool {
        get { UserDefaults.standard.bool(forKey: key) }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }
}

/// What each part of the free table shows, in the order a new player looks at it.
struct PlayTableGuideList: View {
    @Environment(\.learningLanguage) private var language
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var items: [(symbol: String, title: String, detail: String)] {
        [
            ("person.crop.square", language.text("내 카드", "Your cards"),
             language.text(dynamicTypeSize.isAccessibilitySize
                ? "크림색 자리가 나예요. 내 카드 두 장은 상대에게 보이지 않아요."
                : "오른쪽 아래 크림색 자리가 나예요. 내 카드 두 장은 상대에게 보이지 않아요.",
                dynamicTypeSize.isAccessibilitySize
                ? "The cream seat is yours. Only you see your cards."
                : "The cream seat at the bottom right is yours. Only you see your cards.")),
            ("rectangle.on.rectangle", language.text("상대 카드", "Opponents' cards"),
             language.text("상대 카드는 뒤집혀 있어요. 여럿이 끝까지 남으면 카드를 펼쳐 비교해요.",
                           "Opponents' cards stay face down. They turn over at a showdown.")),
            ("square.grid.3x1.below.line.grid.1x2", language.text("공용 카드", "Shared cards"),
             language.text("가운데 카드는 모두가 함께 써요. 세 장, 한 장, 다시 한 장 순서로 펼쳐져요.",
                           "Everyone uses the middle cards. They come out three, one, one.")),
            ("circle.grid.cross", language.text("팟", "The pot"),
             language.text("가운데 숫자는 이번 핸드에 모인 칩이에요. 이긴 사람이 모두 가져가요.",
                           "The middle number is every chip bet this hand. The winner takes it.")),
            ("hand.point.right", language.text("차례", "Whose turn"),
             language.text("밝게 표시된 자리가 행동할 차례예요. 컴퓨터는 한 명씩 차례로 움직이고, 내 차례가 되면 버튼을 누를 수 있어요.",
                           "The highlighted seat acts next. Computers move one at a time, and the buttons open on your turn.")),
            ("arrow.up.arrow.down", language.text("버튼마다 드는 칩", "What each action costs"),
             language.text("폴드하면 칩을 더 내지 않아요. 콜은 버튼에 적힌 칩을 내고, 레이즈는 가격을 더 올려요.",
                           "Folding adds no chips. Calling pays the chips shown. Raising sets a higher price.")),
            ("circle.fill", language.text("자리 옆 칩", "Chips beside a seat"),
             language.text("자리 옆 작은 칩과 숫자는 그 사람이 이번 베팅에서 이미 낸 칩이에요. 처음 두 사람은 카드를 받기 전에 1칩, 2칩(블라인드)을 내요.",
                           "The number by a seat is that player's bet this round. Two players post 1 and 2 chips (the blinds) before the cards.")),
            ("d.circle", language.text("D 표시", "The D button"),
             language.text("D는 딜러 자리예요. 핸드마다 다음 사람에게 넘어가고, 누가 블라인드를 먼저 낼지 정해요.",
                           "D marks the dealer. It moves on each hand and decides who posts the blinds.")),
            ("minus", language.text("버튼 아래 색", "Color under each button"),
             language.text("회색은 포기, 주황은 그대로 따라가기, 초록은 금액을 올리는 선택이에요.",
                           "Gray gives up, amber stays in at the same price, green raises it.")),
            ("lightbulb", language.text("힌트", "Hint"),
             language.text("힌트는 필요할 때만 열어요. 초보자 차트가 고를 행동과 콜 가격을 보여 주고, ‘왜?’를 누르면 계산 과정도 볼 수 있어요.",
                           "Open Hint only when you want it. It shows the beginner chart's pick and the call price. Tap Why? for the math.")),
        ]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(items, id: \.title) { item in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Image(systemName: item.symbol)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(GT.inkSecondary)
                        .frame(width: 24)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.title).font(GT.semibold(16)).foregroundStyle(GT.ink)
                        Text(item.detail).font(GT.body(15)).foregroundStyle(GT.inkSecondary)
                            .lineSpacing(GT.Typography.bodyLineSpacing)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .gtInset(GT.Space.card, firstText: .semibold(16))
                .frame(maxWidth: .infinity, alignment: .leading)
                .gtPanel()
                .accessibilityElement(children: .combine)
            }
        }
    }
}
