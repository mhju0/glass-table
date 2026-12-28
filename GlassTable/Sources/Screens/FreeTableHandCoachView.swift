// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import SwiftUI
import GlassTableDrills
import GlassTableEngine

struct FreeHandReviewHighlight: View {
    @Environment(\.learningLanguage) private var language
    let table: PracticeTableState
    let step: PracticeCoachStep

    static func pick(from steps: [PracticeCoachStep]) -> PracticeCoachStep? {
        let priced = steps.filter { $0.facts.requiredEquityPercent != nil }
        return priced.first { $0.verdict == .risky } ?? priced.first ?? steps.first
    }

    var body: some View {
        let board = table.review.map {
            Array($0.board.prefix(table.frame(after: step.stepIndex).boardCount)).compactMap(Card.init)
        } ?? []
        VStack(alignment: .leading, spacing: GT.Space.related) {
            Text(FreeTableWords.street(step.street, language: language))
                .font(GT.title(20)).accessibilityAddTraits(.isHeader)
            CardRow(cards: table.learnerHole.compactMap(Card.init))
            if !board.isEmpty { CardRow(cards: board) }
            Text(language.text("내 선택 · \(action)", "Choice · \(action)"))
                .font(GT.semibold(16)).fixedSize(horizontal: false, vertical: true)
            Text(reason)
                .font(GT.body(15)).foregroundStyle(GT.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .gtInset(GT.Space.card, firstText: .title(20))
        .gtPanel()
        .accessibilityIdentifier("free-review-highlight")
    }

    private var action: String {
        switch step.action {
        case .fold: language.text("폴드", "Fold")
        case .check: language.text("체크", "Check")
        case .call: language.text("콜 \(step.chips)칩", "Call \(step.chips)")
        case .raise(let total): step.facts.toCall == 0 && step.street != .preflop
            ? language.text("벳 \(step.chips)칩", "Bet \(step.chips)")
            : language.text("\(total)칩까지 레이즈", "Raise to \(total)")
        }
    }

    private var reason: String {
        let facts = step.facts
        if facts.requiredEquityPercent != nil {
            let share = FreeTableWords.potShare(callCost: facts.netCallCost, pot: facts.potAfterCall, in: language)
            return facts.hasPendingOpponentCall
                ? language.text("다른 상대가 콜하지 않으면 본전에 필요한 비율은 \(share)예요.",
                                "Calling breaks even at \(share) if no other player calls.")
                : language.text("콜해서 본전을 내려면 팟에서 이만큼 가져와야 해요. \(share)",
                                "Calling breaks even if you win \(share) on average.")
        }
        if step.action == .check {
            return language.text("체크하면 칩을 더 내지 않고 상대에게 차례를 넘겨요.",
                                 "Checking passes the turn without adding chips to the pot.")
        }
        return FreeTableWords.chartAdvice(step.strength, recommendation: step.recommendation,
                                          isRefundedCall: facts.netCallCost == 0 && !facts.hasPendingOpponentCall,
                                          language: language)
    }
}

/// A finished hand retold one decision at a time: what you held, what the others had
/// done, what it cost, what the beginner chart suggests, and how your choice compares.
/// The last page shows showdown cards and the hand category at each wager.
struct FreeTableHandCoachView: View {
    @Environment(\.learningLanguage) private var language
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(ProgressionModel.self) private var model
    let table: PracticeTableState
    var isExample = false
    /// The saved game this hand belongs to. Only a saved game's replay offers practice
    /// questions, since only it can be reopened at the same frame (schema 20).
    var sessionID: String? = nil
    /// The page a saved return point reopens.
    var startPage = 0
    let onClose: () -> Void
    @State private var page = 0
    @State private var bridge: Bridge?
    @State private var pendingBridge: (scope: CourseReviewScope, point: ReplayReturnPoint, epoch: UUID)?
    @State private var placedStartPage = false
    @State private var riverExpanded = false
    @State private var showsRerun = false

    private struct Bridge: Identifiable {
        let scope: CourseReviewScope
        var id: String { "\(scope)" }
    }

    private var steps: [PracticeCoachStep] { PracticeHandCoach.steps(for: table) }

    var body: some View {
        let steps = steps
        let last = page >= steps.count
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: GT.Space.related) {
                    Text(language.text("\(page + 1) / \(steps.count + 1)", "Step \(page + 1) of \(steps.count + 1)"))
                        .font(GT.semibold(13).monospacedDigit()).foregroundStyle(GT.inkSecondary)
                        .accessibilityIdentifier("coach-progress")
                    if last { summary } else { decision(steps[page]) }
                }
                .gtContentEdge()
                .frame(maxWidth: .infinity, alignment: .leading)
                .id(page)
                .transition(.opacity)
            }
            .accessibilityIdentifier("coach-scroll")
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            GTStepRow(previous: page > 0 ? { move(-1) } : nil, previousID: "coach-back") {
                PrimaryCTAButton(title: last ? language.text("완료", "Done") : language.text("다음", "Next")) {
                    if last { close() } else { move(1) }
                }
                .accessibilityIdentifier(last ? "coach-done" : "coach-next")
            }
            .padding(.horizontal, GT.Space.edge).padding(.top, 10).padding(.bottom, 12)
            .background(GT.felt)
        }
        .background(FeltBackground())
        .gtChrome(leading: { ChromeButton.close(close).accessibilityIdentifier("coach-close") })
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("hand-coach")
        .modifier(ProgressSaveNotice())
        // Once per presentation: the coach appears again when the question closes.
        .onAppear {
            guard !placedStartPage else { return }
            placedStartPage = true
            page = min(max(0, startPage), steps.count)
        }
        .onChange(of: model.saveError) { _, error in
            guard error == nil, let pendingBridge else { return }
            self.pendingBridge = nil
            if model.epoch == pendingBridge.epoch, page == pendingBridge.point.page,
               model.state.replayReturn == pendingBridge.point, model.state.courseReview?.scope == pendingBridge.scope {
                bridge = Bridge(scope: pendingBridge.scope)
            }
        }
        // The question opens over the replay, so closing it lands on the same frame.
        .sheet(isPresented: $showsRerun) {
            if let spot = table.review.flatMap(HandRerunSpot.init) {
                HandRerunView(spot: spot, table: table) { showsRerun = false }
            }
        }
        .fullScreenCover(item: $bridge, onDismiss: clearOwnReturn) { bridge in
            NavigationStack {
                CourseReviewView(initialScope: bridge.scope, closesWhenDone: true).modifier(ProgressSaveNotice())
            }.environment(model)
        }
    }

    private func close() {
        clearOwnReturn()
        onClose()
    }

    /// The original frame stays available in Play until its question is finished.
    private func clearOwnReturn() {
        guard model.state.unfinishedReplayReview == nil,
              let point = model.state.replayReturn, let sessionID,
              point.sessionID == sessionID, point.handID == table.handID else { return }
        _ = model.saveReplayReturn(nil, expectedEpoch: model.epoch)
    }

    /// An optional course question on the skill this frame uses (owner, 2026-12-02 pilot:
    /// call price and showdown ranks). Offered only once that lesson has been studied.
    @ViewBuilder
    private func bridgeButton(_ skill: CourseReviewSkill, title: String, id: String) -> some View {
        let scope = CourseReviewScope.replay(skill)
        if let sessionID, !isExample {
            let point = ReplayReturnPoint(sessionID: sessionID, handID: table.handID, page: page)
            if model.canStartReplayQuestion(skill, at: point) {
                Button {
                    let epoch = model.epoch
                    if model.beginCourseReview(scope, expectedEpoch: epoch, returnPoint: point) {
                        bridge = Bridge(scope: scope)
                    } else if model.saveError != nil {
                        pendingBridge = (scope, point, epoch)
                    }
                } label: {
                    Label(title, systemImage: "arrow.turn.down.right")
                        .gtOutlinedLabel(fills: true)
                }
                .buttonStyle(GTPress())
                .disabled(model.saveError != nil)
                .accessibilityHint(language.text("풀고 나면 이 화면으로 돌아와요.", "You come back to this step afterwards."))
                .accessibilityIdentifier(id)
            }
        }
    }

    private func move(_ delta: Int) {
        pendingBridge = nil
        withAnimation(reduceMotion ? nil : GT.Motion.replayStep) { page += delta }
    }

    // MARK: One decision

    @ViewBuilder
    private func decision(_ step: PracticeCoachStep) -> some View {
        let frame = table.frame(after: step.stepIndex)
        let board = Array((table.review?.board ?? []).prefix(frame.boardCount)).compactMap(Card.init)
        Text(FreeTableWords.street(step.street, language: language))
            .font(GT.title(28))
            .foregroundStyle(GT.ink)
            .accessibilityAddTraits(.isHeader)
        if isExample {
            Text(language.text("A 자리로 다시 보는 연습 핸드", "Example hand from seat A"))
                .font(GT.body(15))
                .foregroundStyle(GT.inkSecondary)
                .accessibilityIdentifier("coach-example")
        }
        let pot = language.text("팟 \(frame.pot)칩", "Pot \(frame.pot)")
        TableSurface(seats: replaySeats(frame), center: TableCenter(board: board, reservesBoard: true,
            potTotal: pot, potSpoken: pot))
            .accessibilityIdentifier("coach-table")
        section(isExample ? language.text("A의 행동", "Seat A’s move")
                          : language.text("선택한 행동", "Choice")) {
            Text(actionLine(step)).font(GT.title(22))
            if !isExample {
                HStack(alignment: .firstTextBaseline, spacing: GT.Space.compact) {
                    Image(systemName: step.verdict == .risky ? "arrow.turn.up.right" : "checkmark")
                        .accessibilityHidden(true)
                    Text(verdictLine(step.verdict))
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("coach-verdict")
                }
                .font(GT.semibold(15))
                .foregroundStyle(step.verdict == .risky ? GT.retryInk : GT.ink)
            }
            if step.facts.toCall > 0 {
                Text(language.text("팟 \(step.facts.pot)칩 · 콜 \(step.facts.toCall)칩",
                                   "Pot \(step.facts.pot) · Call \(step.facts.toCall)"))
                    .font(GT.body(14).monospacedDigit())
            }
            if step.facts.toCall > 0, let explanation = priceExplanation(step) {
                Text(explanation).font(GT.body(14))
            }
            Text(strengthLine(step)).font(GT.body(14))
            if step.facts.startingHandTopPercent != nil {
                Text(language.text("시작 패 순위는 승률과 달라요.", "Hand rank isn’t win probability."))
                    .font(GT.body(13)).foregroundStyle(GT.inkSecondary)
            }
        }
        if !isExample || !step.pressure.isEmpty {
            DisclosureGroup(language.text("상대 행동과 차트", "Opponent actions and chart")) {
                VStack(alignment: .leading, spacing: 10) {
                    if !isExample {
                        let facts = step.facts
                        Text(FreeTableWords.chartAdvice(step.strength, recommendation: step.recommendation,
                            isRefundedCall: facts.netCallCost == 0 && !facts.hasPendingOpponentCall,
                            language: language))
                    }
                    ForEach(step.pressure, id: \.seat) { pressure in
                        Text(pressureLine(pressure, street: step.street))
                    }
                }
                .font(GT.body(14))
                .padding(.top, 6)
                .fixedSize(horizontal: false, vertical: true)
            }
            .font(GT.semibold(15)).tint(GT.cta)
            .padding(.vertical, GT.Space.compact)
            .frame(minHeight: 44)
            .accessibilityIdentifier("coach-decision-details")
        }
        if step.facts.toCall > 0 {
            bridgeButton(.d5, title: language.text("콜 가격 문제 풀어 보기", "Practice finding the call price"),
                         id: "coach-bridge-call-price")
        }
    }

    private func replaySeats(_ frame: PracticeTableFrame) -> [TableSeat] {
        let places: [TableSeat.Place] = switch table.seatCount {
        case 2: [.bottomTrailing, .topLeading]
        case 3: [.bottomTrailing, .topLeading, .topTrailing]
        default: [.bottomTrailing, .bottomLeading, .topLeading, .topTrailing]
        }
        return (0..<table.seatCount).map { seat in
            let out = table.isOut(seat, settled: false)
            let status: String?
            if out { status = language.text("탈락", "Out") }
            else if frame.folded[seat] { status = language.text("폴드", "Folded") }
            else if let event = frame.lastEvent[seat] {
                if case .raise(let total) = event.action, event.label == "raise" {
                    status = language.text("\(total)칩까지 레이즈", "Raise to \(total)")
                } else {
                    status = FreeTableWords.event(event, language: language)
                }
            } else if frame.stacks[seat] == 0 {
                status = language.text("올인", "All in")
            } else { status = nil }
            return TableSeat(id: "coach-seat-\(seat)", place: places[seat],
                             name: seatName(seat, in: language), status: status,
                             tone: seat == 0 ? .action : .neutral, isActive: seat == 0,
                             isFolded: frame.folded[seat], isDealer: table.dealer == seat,
                             hand: seat == 0 ? .faceUp(table.learnerHole.highCardFirst.compactMap(Card.init)) : .none,
                             stack: out ? nil : frame.stacks[seat], committed: frame.streetCommitted[seat],
                             isHero: seat == 0)
        }
    }

    private func strengthLine(_ step: PracticeCoachStep) -> String {
        let top = PracticeDecisionFacts.startingHandRank(step.facts.startingHandTopPercent ?? 0, language: language)
        let made = step.facts.madeHand.map { DrillTerms.hand($0, in: language) } ?? ""
        if isExample { return step.facts.startingHandTopPercent != nil ? top : made }
        return switch step.strength {
        case .premium: language.text("\(top). 아주 좋은 패예요.", "\(top). A very good hand.")
        case .playable: language.text("\(top). 해 볼 만한 패예요.", "\(top). Worth playing.")
        case .weak: language.text("\(top). 약한 쪽에 속해요.", "\(top). On the weak side.")
        case .strong: language.text("\(made). 강한 패예요.", "\(made). A strong hand.")
        case .topPair: language.text("\(made). 보드에서 가장 높은 페어예요.", "\(made). The best pair on the board.")
        case .weakPair: language.text("\(made). 페어지만 더 높은 페어에 져요.", "\(made). A pair, but higher pairs beat it.")
        case .draw: language.text("아직 완성되지 않았어요. 카드 한 장이 더 맞으면 강해져요(드로우).", "Not made yet. One more matching card makes it strong (a draw).")
        case .air: language.text("페어도 드로우도 없어요.", "No pair and no draw.")
        }
    }

    /// What a bet from this player usually means, read from the habits it publishes.
    private func pressureLine(_ pressure: PracticeCoachStep.Pressure, street: PracticeStreet) -> String {
        let name = seatName(pressure.seat, in: language)
        if isExample {
            switch pressure.label {
            case "fold": return language.text("\(KO.topic(name)) 폴드했어요.", "\(name) folded.")
            case "check": return language.text("\(KO.topic(name)) 체크했어요.", "\(name) checked.")
            case "call": return language.text("\(KO.topic(name)) \(pressure.chips)칩을 콜했어요.",
                                               "\(name) called for \(DrillTerms.count(pressure.chips, " chips")).")
            default: return language.text("\(KO.topic(name)) \(pressure.chips)칩을 냈어요.",
                                          "\(name) put in \(DrillTerms.count(pressure.chips, " chips")).")
            }
        }
        // A hidden style is never read out while the game is live (D75).
        let hidden = model.isStyleHidden(seat: pressure.seat, in: table)
        let style = hidden ? nil : table.computerSeats.first { $0.seat == pressure.seat }?.style
        switch pressure.label {
        case "fold": return language.text("\(KO.topic(name)) 포기했어요.", "\(name) folded.")
        case "check": return language.text("\(KO.topic(name)) 체크했어요. 강한 패라면 보통 벳했을 거예요.",
                                           "\(name) checked. With a strong hand they would usually bet.")
        case "call": return language.text("\(KO.topic(name)) \(pressure.chips)칩을 콜했어요. 계속할 만한 패라는 뜻이에요.",
                                          "\(name) called \(pressure.chips). They have something worth continuing with.")
        default:
            let amount = language.text("\(KO.topic(name)) \(pressure.chips)칩을 걸었어요.", "\(name) put in \(pressure.chips).")
            if hidden, street != .preflop { return amount }
            guard street != .preflop, let style else {
                return amount + " " + language.text("시작 패가 좋다는 뜻이에요.", "That says their starting hand is good.")
            }
            if style == .casual {
                return amount + " " + language.text("보통 탑 페어 이상이지만, 가끔은 아무것도 없이 걸어요(블러프).",
                                                    "Usually top pair or better, but sometimes nothing at all (a bluff).")
            }
            let holds = MadeHand.allCases.filter { style.postflop.bets.contains($0) }
                .map { DrillTerms.madeHandInSentence($0, in: language) }.joined(separator: ", ")
            return amount + " " + language.text("이 스타일이 먼저 거는 패: \(holds).", "This style bets first with: \(holds).")
        }
    }

    private func priceExplanation(_ step: PracticeCoachStep) -> String? {
        let facts = step.facts
        guard !isExample, facts.requiredEquityPercent != nil else { return nil }
        let share = FreeTableWords.potShare(callCost: facts.netCallCost, pot: facts.potAfterCall, in: language)
        let threshold = facts.hasPendingOpponentCall
            ? language.text("다른 상대가 콜하지 않으면 본전에 필요한 비율은 \(share)예요.",
                            "If no other player calls, break-even equity is \(share).")
            : language.text("본전에 필요한 비율은 \(share)예요.", "Break-even equity is \(share).")
        guard facts.netCallCost < facts.toCall else { return threshold }
        let afterRefund = facts.hasPendingOpponentCall
            ? language.text("그 경우 반환 후 \(facts.netCallCost)칩이 들어요.",
                            "In that case, the cost after refunds is \(DrillTerms.count(facts.netCallCost, " chips")).")
            : language.text("반환 후 \(facts.netCallCost)칩이 들어요.",
                            "The cost after refunds is \(DrillTerms.count(facts.netCallCost, " chips")).")
        return threshold + " " + afterRefund
    }

    private func actionLine(_ step: PracticeCoachStep) -> String {
        switch step.action {
        case .fold: language.text("포기", "Fold")
        case .check: language.text("체크", "Check")
        case .call: language.text("콜 \(step.chips)칩", "Call \(step.chips)")
        case .raise: step.facts.toCall == 0 && step.street != .preflop
            ? language.text("벳 \(step.chips)칩", "Bet \(step.chips)")
            : language.text("레이즈 · \(step.chips)칩 더 냄", "Raise · \(step.chips) more in")
        }
    }

    private func verdictLine(_ verdict: PracticeCoachStep.Verdict) -> String {
        switch verdict {
        case .good: language.text("초보자 차트와 같은 선택이에요.", "Good: matches the chart.")
        case .fine: language.text("초보자 차트에서 괜찮은 선택으로 봐요.", "Fine: the beginner chart accepts this choice.")
        case .risky: language.text("초보자 차트는 다른 선택을 권해요.", "Risky: the beginner chart recommends another choice.")
        }
    }

    // MARK: Last page

    /// Two ways to ask what the cards decided: one other river, or every run-out (D72, D84).
    @ViewBuilder private func otherCards(_ review: PracticeTableReview) -> some View {
        let comparison = RiverReplayComparison(review)
        let canRunAgain = HandRerunSpot(review) != nil
        if !isExample, comparison != nil || canRunAgain {
            section(language.text("카드가 달랐다면", "If the cards had changed")) {
                VStack(alignment: .leading, spacing: 0) {
                    if let comparison {
                        // A plain button before its content: on device, DisclosureGroup put the
                        // expanded content ahead of its own control in VoiceOver order, so a swipe
                        // after expanding skipped the comparison.
                        Button { riverExpanded.toggle() } label: {
                            otherCardsRow(language.text("리버가 바뀌면?", "What if the river changed?"),
                                          turned: riverExpanded)
                        }
                        .buttonStyle(.plain)
                        .accessibilityValue(riverExpanded ? language.text("펼침", "Expanded")
                                                          : language.text("접힘", "Collapsed"))
                        .accessibilityIdentifier("coach-river-disclosure")
                        if riverExpanded {
                            RiverReplayView(comparison: comparison)
                                .padding(.top, GT.Space.compact)
                                .padding(.bottom, canRunAgain ? GT.Space.related : 0)
                        }
                    }
                    if canRunAgain {
                        if comparison != nil { Divider() }
                        Button { showsRerun = true } label: {
                            otherCardsRow(language.text("이 판을 다시 돌려 보면?", "What if this hand ran again?"))
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("coach-rerun")
                    }
                }
            }
        }
    }

    private func otherCardsRow(_ title: String, turned: Bool = false) -> some View {
        HStack(spacing: GT.Space.compact) {
            Text(title)
                .font(GT.semibold(15))
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.right")
                .font(.system(size: 14, weight: .semibold))
                .rotationEffect(.degrees(turned ? 90 : 0))
                .accessibilityHidden(true)
        }
        .foregroundStyle(GT.cta)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }

    @ViewBuilder private var summary: some View {
        Text(language.text("결과", "How it ended")).font(GT.title(28))
        if let review = table.review {
            let net = review.endingStacks[0] - review.startingStacks[0]
            section(isExample ? language.text("A의 칩", "Seat A’s chips") : language.text("칩", "Chips")) {
                Text(net > 0 ? language.text("+\(net)칩", "+\(net) chips")
                     : net < 0 ? language.text("−\(-net)칩", "−\(-net) chips") : language.text("±0칩", "±0 chips"))
                    .font(GT.title(24).monospacedDigit())
                if !isExample {
                    Text(language.text("칩 결과와 초보자 차트의 평가는 달라요. 이 차트는 몇 가지 단순한 규칙이며, 최적의 선택을 계산한 것은 아니에요.",
                                   "Chip results and beginner-chart reviews measure different things. This chart uses a few simple rules and does not calculate optimal play."))
                        .font(GT.body(14)).foregroundStyle(GT.inkSecondary)
                }
            }
            if let showdown = review.bestFiveShowdownPair,
               let pair = bestFivePair(review, winner: showdown.winner, rival: showdown.rival) {
                section(language.text("가장 좋은 5장", "Best five of seven")) {
                    BestFiveComparison(pair: pair)
                }
                bridgeButton(.bestFive, title: language.text("가장 좋은 5장 문제 풀어 보기", "Practice picking the best five"),
                             id: "coach-bridge-showdown")
            }
            otherCards(review)
            let shown = (1..<table.seatCount).filter { seat in
                review.pots.contains { $0.eligibleSeats.count > 1 && $0.eligibleSeats.contains(seat) }
            }
            let reveals = isExample ? [] : PracticeHandCoach.reveals(for: table)
            if shown.isEmpty {
                section(language.text("상대 카드", "Their cards")) {
                    Text(language.text("쇼다운까지 가지 않아서 상대 카드는 공개되지 않았어요.",
                                       "The hand ended before a showdown, so their cards stayed hidden."))
                        .font(GT.body(15))
                }
            }
            ForEach(shown, id: \.self) { seat in
                section(seatName(seat, in: language)) {
                    cards(review.holeCards[seat], size: 54)
                    if review.board.count == 5,
                       let all = Card.parse((review.holeCards[seat] + review.board).joined()) {
                        Text(DrillTerms.hand(bestHandOfAny(all), in: language)).font(GT.semibold(15))
                    }
                    ForEach(reveals.filter { $0.seat == seat }, id: \.eventIndex) { reveal in
                        Text(revealLine(reveal)).font(GT.body(15))
                            .foregroundStyle(GT.ink)
                            .accessibilityIdentifier(reveal.wasBluff ? "coach-bluff" : "coach-honest-bet")
                    }
                }
            }
        }
    }

    /// The showdown's winner against whoever came closest; you are "내 패", the others
    /// go by their seat names.
    private func bestFivePair(_ review: PracticeTableReview, winner: Int, rival: Int) -> BestFivePair? {
        guard let board = Card.parse(review.board.joined()),
              let first = Card.parse(review.holeCards[winner].joined()),
              let second = Card.parse(review.holeCards[rival].joined()) else { return nil }
        func owner(_ seat: Int) -> BestFiveOwner {
            seat == 0 && !isExample ? .learner : .seat(korean: seatName(seat, in: .korean),
                                                       english: seatName(seat, in: .english))
        }
        return BestFivePair(first: first, firstOwner: owner(winner),
                            second: second, secondOwner: owner(rival), board: board)
    }

    private func seatName(_ seat: Int, in language: LearningLanguage) -> String {
        guard isExample else { return FreeTableWords.seatName(seat, language: language) }
        let letter = ["A", "B", "C", "D"][seat]
        return language.text(letter, "Seat \(letter)")
    }

    private func revealLine(_ reveal: PracticeCoachReveal) -> String {
        FreeTableCoachWords.revealLine(street: reveal.street, held: reveal.held,
            raised: table.events[reveal.eventIndex].label == "raise", language: language)
    }

    // MARK: Pieces

    private func section<Content: View>(_ title: String, onTable: Bool = false,
                                        @ViewBuilder content: () -> Content) -> some View {
        let panel = RoundedRectangle(cornerRadius: GT.Radius.panel, style: .continuous)
        return VStack(alignment: .leading, spacing: GT.Space.compact) {
            Text(title).font(GT.semibold(13)).foregroundStyle(onTable ? GT.onTableSecondary : GT.inkSecondary)
            content()
        }
        .foregroundStyle(onTable ? GT.onTable : GT.ink)
        .fixedSize(horizontal: false, vertical: true)
        .gtInset(GT.Space.card, firstText: .semibold(13))
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            if onTable {
                TableFeltSurface()
            } else {
                panel.fill(GT.glass).overlay(panel.strokeBorder(GT.border, lineWidth: 1))
            }
        }
    }

    private func cards(_ raw: [String], size: CGFloat) -> some View {
        HStack(spacing: 5) {
            ForEach(raw, id: \.self) { text in
                if let card = Card(text) { PlayingCardView(card: card, size: size) }
            }
        }
    }
}

enum FreeTableCoachWords {
    static func revealLine(street: PracticeStreet, held: MadeHand, raised: Bool,
                           language: LearningLanguage) -> String {
        let streetName = FreeTableWords.street(street, language: language)
        let action = raised ? language.text("레이즈", "raise") : language.text("벳", "bet")
        let category = held == .air
            ? language.text("페어·드로우 없음", "no pair and no draw")
            : DrillTerms.madeHandInSentence(held, in: language)
        return language.text("\(streetName) \(action) 당시 패: \(category)",
                             "\(streetName) \(action): \(category)")
    }
}
