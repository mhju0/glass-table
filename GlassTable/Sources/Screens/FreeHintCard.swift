// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import SwiftUI
import GlassTableDrills
import GlassTableEngine

/// The free table's Hint, above the action buttons: the beginner chart's pick, one short
/// line about the hand and the break-even bar. "Why?" swaps the bar for the price rows.
struct FreeHintCard: View {
    @Environment(\.learningLanguage) private var language
    @Environment(\.dynamicTypeSize) private var typeSize
    let hint: PracticeHint
    let expanded: Bool
    let onWhy: () -> Void
    let onClose: () -> Void
    var showsControls = true
    @State private var detailsOpen = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: GT.Radius.panel, style: .continuous)
        VStack(alignment: .leading, spacing: 8) {
            topRow
            Text(Self.line(hint, in: language))
                .font(GT.semibold(15)).foregroundStyle(GT.supportInk)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("free-hint-line")
            // Shown open or closed: the advice follows the chart even when the numbers
            // seem to point the other way (F23).
            if Self.numbersAreReference(hint) {
                Text(language.text("이 앱의 조언은 초보자 차트를 따라요. 아래 숫자는 참고용이라 조언과 다를 수 있어요.",
                                   "The advice follows the beginner chart. The numbers are for reference and may not agree."))
                    .font(GT.semibold(13)).foregroundStyle(GT.supportInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("free-hint-reference-note")
            }
            if expanded {
                // The conclusion first: what the chart says, then why the numbers may differ.
                Text(Self.rule(hint, in: language))
                    .font(GT.body(14)).foregroundStyle(GT.supportInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("free-hint-rule")
                rows
            } else if !typeSize.isAccessibilitySize, let needShare = hint.breakEvenShare {
                FreeHintBar(needText: FreeTableWords.neededPercent(callCost: hint.callCost, pot: hint.potAfterCall,
                                                                   comparedTo: Self.comparedWinShare(hint)),
                            needSpoken: FreeTableWords.potShare(callCost: hint.callCost, pot: hint.potAfterCall,
                                                                comparedTo: Self.comparedWinShare(hint), in: language),
                            needShare: needShare, winText: Self.estimatedShare(hint),
                            plottedShare: hint.hasPendingOpponentCall ? nil : hint.winShare,
                            assumptions: comparisonNotes)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(GT.supportFill, in: shape)
        .overlay(shape.strokeBorder(GT.supportEdge, lineWidth: 1).allowsHitTesting(false))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("free-hint")
    }

    private var topRow: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 4))
        return layout {
            let verdict = Self.verdictName(hint, in: language)
            VStack(alignment: .leading, spacing: 2) {
                Text(language.text("초보자 차트", "Beginner chart"))
                    .font(GT.semibold(12)).foregroundStyle(GT.supportInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityHidden(true)
                Text(verdict)
                    .font(GT.title(16)).foregroundStyle(GT.onCTA)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .background(GT.green, in: RoundedRectangle(cornerRadius: GT.Radius.tile, style: .continuous))
                    .accessibilityLabel(language.text("초보자 차트의 선택: \(verdict)",
                                                      "Beginner chart's pick: \(verdict)"))
                    .accessibilityIdentifier("free-hint-verdict")
            }
            if showsControls {
                if !typeSize.isAccessibilitySize { Spacer(minLength: 8) }
                controls
            }
        }
    }

    private var controls: some View {
        HStack(spacing: 4) {
            Button(action: onWhy) {
                Text(expanded ? language.text("접기", "Hide") : language.text("왜?", "Why?"))
                    .font(GT.semibold(15)).foregroundStyle(GT.supportInk)
                    .fixedSize()
                    .padding(.horizontal, 8)
                    .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(GTPress())
            .accessibilityHint(expanded ? language.text("계산을 접어요", "Folds the math away")
                                        : language.text("이 선택의 계산을 보여 줘요", "Shows the math behind this pick"))
            .accessibilityIdentifier("free-hint-why")
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 15, weight: .semibold)).foregroundStyle(GT.supportInk)
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(GTPress())
            .accessibilityLabel(language.text("힌트 닫기", "Close hint"))
            .accessibilityIdentifier("free-hint-close")
        }
    }

    /// Right-aligned numbers, one fact per row.
    private var rows: some View {
        VStack(alignment: .leading, spacing: 6) {
            if hint.toCall > 0 {
                row(language.text("가져올 수 있는 팟", "Pot you can win"), chips(hint.potAfterCall), id: "pot")
                let refunded = hint.callCost < hint.toCall
                if refunded && hint.hasPendingOpponentCall {
                    row(language.text("지금 넣는 칩", "Chips to put in now"), chips(hint.toCall), id: "cost")
                    row(language.text("반환될 수 있는 칩", "Possible refund"),
                        chips(hint.toCall - hint.callCost), id: "possible-refund")
                } else {
                    row(refunded ? language.text("반환 후 콜 비용", "Call cost after refunds")
                        : language.text("콜 비용", "Cost to call"), chips(hint.callCost), id: "cost")
                }
                if hint.breakEvenShare != nil {
                    Divider().overlay(GT.supportEdge.opacity(0.5))
                    row(language.text("본전에 필요한 몫", "Break-even share"),
                        FreeTableWords.neededPercent(callCost: hint.callCost, pot: hint.potAfterCall,
                                                     comparedTo: Self.comparedWinShare(hint)), id: "need")
                    if let winText = Self.estimatedShare(hint) {
                        row(Self.numbersAreReference(hint) ? language.text("예상 팟 몫 (참고)", "Estimated pot share (reference)")
                            : language.text("예상 팟 몫", "Estimated pot share"), winText, id: "win")
                    }
                    if hint.winPercent != nil || hint.hasContestedSidePot || !comparisonNotes.isEmpty {
                        detailsToggle
                        if detailsOpen { assumptionTexts }
                    }
                }
            } else {
                row(language.text("팟", "Pot"), chips(hint.potAfterCall), id: "pot")
                row(language.text("체크 비용", "Cost to check"), language.text("무료", "Free"), id: "cost")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("free-hint-rows")
    }

    private var detailsToggle: some View {
        Button { withAnimation(.easeOut(duration: 0.15)) { detailsOpen.toggle() } } label: {
            HStack(spacing: 6) {
                Text(language.text("자세히", "Details"))
                Image(systemName: detailsOpen ? "chevron.up" : "chevron.down").imageScale(.small)
                    .accessibilityHidden(true)
            }
            .font(GT.semibold(14)).foregroundStyle(GT.supportInk)
            .frame(minHeight: 44, alignment: .leading).contentShape(Rectangle())
        }
        .buttonStyle(GTPress())
        .accessibilityValue(detailsOpen ? language.text("펼침", "Expanded") : language.text("접힘", "Collapsed"))
        .accessibilityHint(language.text("계산에 쓴 가정을 보여 줘요", "Shows the assumptions behind the numbers"))
        .accessibilityIdentifier("free-hint-details")
    }

    /// The assumptions stay one tap away, not removed.
    private var assumptionTexts: some View {
        VStack(alignment: .leading, spacing: 6) {
            if hint.winPercent != nil {
                Text(hint.winFollowsActions
                     ? language.text("상대 행동에 맞는 패로 추정했어요. 무승부면 팟을 나눠요.",
                                     "Counts hands that fit their play. Ties split the pot.")
                     : language.text("행동만으로 패를 좁힐 수 없는 상대는 모든 패를 넣고 계산했어요. 무승부면 팟을 나눠요.",
                                     "Players whose actions say little could hold any hand. Ties split the pot."))
                    .font(GT.body(13)).foregroundStyle(GT.supportInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("free-hint-win-basis")
            } else if hint.hasContestedSidePot {
                Text(language.text("사이드 팟이 생길 수 있어 예상 몫을 표시하지 않아요.",
                                   "No estimate: a side pot can change your share."))
                    .font(GT.body(13)).foregroundStyle(GT.supportInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("free-hint-win-basis")
            }
            if !comparisonNotes.isEmpty {
                Text(comparisonNotes)
                    .font(GT.body(13)).foregroundStyle(GT.supportInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("free-hint-assumptions")
            }
        }
    }

    private var comparisonNotes: String { Self.comparisonNotes(hint, expanded: expanded, in: language) }

    private func row(_ label: String, _ value: String, id: String) -> some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))
        return layout {
            Text(label).font(GT.body(14)).foregroundStyle(GT.supportInk)
                .fixedSize(horizontal: false, vertical: true)
            if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
            Text(value).font(GT.semibold(15).monospacedDigit()).foregroundStyle(GT.supportInk)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("free-hint-row-\(id)")
    }

    private func chips(_ count: Int) -> String {
        language.text("\(count)칩", "\(count)")
    }

    // MARK: Copy

    static func verdictName(_ hint: PracticeHint, in language: LearningLanguage) -> String {
        switch hint.verdict {
        case .fold: language.text("폴드", "Fold")
        case .check: language.text("체크", "Check")
        case .call: hint.isAllInCall ? language.text("올인 콜", "All-in call") : language.text("콜", "Call")
        case .raise: hint.toCall == 0 && hint.boardCount >= 3
            ? language.text("벳", "Bet") : language.text("레이즈", "Raise")
        }
    }

    /// What the numbers assume. The dock grows with this note, so `FreeTableLineParityTests`
    /// holds every combination to the same number of lines in both languages.
    static func comparisonNotes(_ hint: PracticeHint, expanded: Bool, in language: LearningLanguage) -> String {
        var notes: [String] = []
        if hint.hasPendingOpponentCall {
            notes.append(language.text("다른 상대가 콜하지 않을 때의 계산이에요.",
                                       "This assumes no other player calls."))
            if hint.winPercent != nil {
                notes.append(language.text("예상 몫은 남은 상대 모두와 견준 값이에요.",
                                           "The estimate is against everyone left."))
            }
        }
        if !expanded, hint.winPercent != nil, !hint.winFollowsActions {
            notes.append(language.text("행동만으로 패를 좁힐 수 없는 상대는 모든 패를 넣고 계산했어요.",
                                       "Players whose actions say little could hold any hand."))
        }
        if hint.winPercent != nil {
            switch (hint.winIsSampled, hint.boardCount < 5) {
            case (true, true):
                notes.append(language.text("추가 베팅이 없다고 보고, 가능한 경우 중 일부를 뽑아 추정했어요.",
                                           "Estimated from sampled deals, with no further betting."))
            case (true, false):
                notes.append(language.text("가능한 경우 중 일부를 뽑아 추정했어요.", "Estimated from sampled deals."))
            case (false, true):
                notes.append(language.text("예상 몫은 추가 베팅이 없다고 보고 계산해요.",
                                           "The estimate assumes no further betting."))
            case (false, false): break
            }
        }
        if hint.winPercent != nil, hint.boardCount == 5, !hint.potAfterCall.isMultiple(of: 2) {
            notes.append(language.text("무승부면 팟을 똑같이 나눠 추정해요. 남는 칩은 자리 순서대로 가요.",
                                       "The estimate splits ties. An odd chip goes by seat order."))
        }
        if let fallsShort = hint.isEstimateBelowBreakEven {
            notes.append(fallsShort
                         ? language.text("예상 몫이 본전에 못 미쳐요.", "The estimate is below break-even.")
                         : language.text("예상 몫이 본전 이상이에요.", "The estimate reaches break-even."))
        }
        return notes.joined(separator: " ")
    }

    /// One short line about the hand as it stands.
    static func line(_ hint: PracticeHint, in language: LearningLanguage) -> String {
        if let hand = hint.madeHand { return DrillTerms.hand(hand, in: language) }
        return switch hint.strength {
        case .premium: language.text("강한 시작 패예요.", "A strong starting hand.")
        case .playable: language.text("괜찮은 시작 패예요.", "A decent starting hand.")
        case .weak: language.text("약한 시작 패예요.", "A weak starting hand.")
        case .strong: language.text("투 페어 이상이에요.", "Two pair or better.")
        case .topPair: language.text("탑 페어예요.", "Top pair.")
        case .weakPair: language.text("약한 페어예요.", "A weak pair.")
        case .draw: language.text("아직 완성되지 않은 드로우예요.", "A draw, not made yet.")
        case .air: hint.boardCount >= 5 ? language.text("페어가 없어요.", "No pair.")
            : language.text("아직 페어가 없어요.", "No pair yet.")
        }
    }

    /// The own share the need line is compared with, when the card shows both precisely.
    static func comparedWinShare(_ hint: PracticeHint) -> Double? {
        hint.isEstimateBelowBreakEven != nil ? hint.winShare : nil
    }

    /// True when the chart's pick and the estimate point different ways.
    static func numbersAreReference(_ hint: PracticeHint) -> Bool {
        // Preflop the estimate is not compared (isEstimateBelowBreakEven is nil there), but
        // the card still shows both numbers, so compare them directly.
        guard let win = hint.winShare, let need = hint.breakEvenShare else { return false }
        let below = hint.isEstimateBelowBreakEven ?? (win < need)
        return hint.verdict == .fold ? !below : below
    }

    static func estimatedShare(_ hint: PracticeHint) -> String? {
        if hint.isEstimateBelowBreakEven != nil, let share = hint.winShare {
            guard let need = hint.breakEvenShare else { return "\(WholePercent.text(share * 100))%" }
            return "\(WholePercent.comparedTexts(share * 100, need * 100).0)%"
        }
        return hint.winPercent.map { "\($0)%" }
    }

    static func rule(_ hint: PracticeHint, in language: LearningLanguage) -> String {
        FreeTableWords.chartAdvice(hint.strength, recommendation: hint.verdict,
                                   isRefundedCall: hint.callCost == 0 && !hint.hasPendingOpponentCall,
                                   language: language)
    }
}

/// The break-even line on a 0–100% track, with the learner's estimate when one exists.
struct FreeHintBar: View {
    @Environment(\.learningLanguage) private var language
    let needText: String
    /// The same share in words, for VoiceOver.
    let needSpoken: String
    let needShare: Double
    let winText: String?
    let plottedShare: Double?
    let assumptions: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            BreakEvenTrack(share: plottedShare, threshold: needShare)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                // The left slot holds the learner's estimate once there is one.
                if let winText {
                    Text(language.text("예상 팟 몫 \(winText)", "Est. pot share \(winText)"))
                        .accessibilityIdentifier("free-hint-win")
                }
                Spacer(minLength: 0)
                Text(language.text("필요 ", "Need ") + needText)
                    .accessibilityIdentifier("free-hint-need")
            }
            .font(GT.semibold(13).monospacedDigit()).foregroundStyle(GT.supportInk)
            .fixedSize(horizontal: false, vertical: true)
            if !assumptions.isEmpty {
                Text(assumptions)
                    .font(GT.body(13)).foregroundStyle(GT.supportInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(barLabel)
        .accessibilityIdentifier("free-hint-bar")
    }

    private var barLabel: String {
        let needLine = language.text("\(needSpoken)만큼 가져와야 본전이에요.", "To break even you need \(needSpoken).")
        let estimate = winText.map {
            language.text("예상 팟 몫 \($0).", "Estimated pot share \($0).")
        } ?? ""
        return [estimate, needLine, assumptions].filter { !$0.isEmpty }.joined(separator: " ")
    }
}

/// Shared 0–100% scale for live and replay evidence. Callers keep the exact
/// values beside the fill and break-even rule.
struct BreakEvenTrack: View {
    let share: Double?
    let threshold: Double

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            ZStack(alignment: .leading) {
                ZStack(alignment: .leading) {
                    Rectangle().fill(GT.progressTrack)
                    if let share {
                        Rectangle().fill(GT.green).frame(width: width * min(max(share, 0), 1))
                    }
                }
                .frame(height: 6)
                .clipShape(Capsule())
                Rectangle().fill(GT.ink)
                    .frame(width: 2, height: 14)
                    .offset(x: max(0, min(width * threshold - 1, width - 2)))
            }
            .frame(height: 14)
        }
        .frame(height: 14)
        .accessibilityHidden(true)
    }
}

struct FreeHintExplanation: View {
    @Environment(\.learningLanguage) private var language
    let hint: PracticeHint
    let board: [Card]
    let hole: [Card]
    let onBack: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: GT.Space.section) {
                Text(language.text("이 선택을 권하는 이유", "Why this choice?"))
                    .font(GT.title(26)).accessibilityAddTraits(.isHeader)
                HStack(spacing: 6) {
                    ForEach(hole, id: \.self) { PlayingCardView(card: $0, size: 43) }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel(language.text("내 카드", "Your cards"))
                if !board.isEmpty {
                    CardRow(cards: board)
                        .accessibilityElement(children: .contain)
                        .accessibilityLabel(language.text("공용 카드", "Shared cards"))
                }
                FreeHintCard(hint: hint, expanded: true, onWhy: {}, onClose: {}, showsControls: false)
            }
            .gtContentEdge()
        }
        .accessibilityIdentifier("free-hint-explanation")
        .safeAreaInset(edge: .bottom, spacing: 0) {
            PrimaryCTAButton(title: language.text("선택으로 돌아가기", "Back to decision"), action: onBack)
                .accessibilityIdentifier("free-hint-back-to-decision")
                .padding(GT.Space.edge)
                .background(GT.felt)
        }
        .background(FeltBackground())
    }
}
