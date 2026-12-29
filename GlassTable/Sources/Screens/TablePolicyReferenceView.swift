// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import SwiftUI
import GlassTableEngine
import GlassTableDrills

/// The table opponent's real, deterministic policy. This is a reference view over
/// `TableHand.policy`, so the explanation and the bot can never drift into two rules.
struct TablePolicyReferenceView: View {
    @Environment(\.learningLanguage) private var language
    let hand: TableHand
    let onClose: () -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: GT.Space.section) {
                    // A title in the content, like every other sheet, rather than centred
                    // in a system bar beside the close control.
                    VStack(alignment: .leading, spacing: 4) {
                        Text(language.text("이 상대의 플레이 규칙", "How this opponent plays"))
                            .font(GT.title(22)).foregroundStyle(GT.onFelt)
                            .accessibilityAddTraits(.isHeader)
                        Text(language.text("상대 스타일 · ", "Opponent style · ") + hand.villain.beginnerTitle(in: language))
                            .font(GT.body(14)).foregroundStyle(GT.onFeltSecondary)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    rangeSummary
                    policySection(title: language.text("포스트플랍 기본 · 상대가 먼저 행동할 때",
                                                       "Postflop basics · opponent acts first")) { bucket in
                        hand.policy.opens(with: bucket)
                            ? language.text("벳 · 팟의 \(pctText(hand.policy.betFraction * 100))%",
                                            "Bet · \(pctText(hand.policy.betFraction * 100))% of pot")
                            : language.text("체크", "Check")
                    }
                    policySection(title: language.text("포스트플랍 기본 · 내가 벳했을 때",
                                                       "Postflop basics · you bet")) { bucket in
                        switch hand.policy.response(toBetWith: bucket) {
                        case .fold: return language.text("폴드", "Fold")
                        case .call: return language.text("콜", "Call")
                        case .raise: return language.text("레이즈", "Raise")
                        }
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        SectionLabel(text: language.text("이 테이블에서 쓰는 규칙", "Rules this table uses"))
                        Text(language.text(
                            "남은 스택보다 크게 벳할 수 없어요. 리버까지 완성되지 않은 드로우는 노페어로 봐요. "
                            + "그 라운드에 이미 레이즈가 있었거나 스택이 모자라면, 레이즈할 패도 콜만 해요. "
                            + "내가 상대의 벳을 레이즈하면 상대는 다시 올리지 않고, 폴드하지 않는 패로는 콜해요.",
                            "Bets can't exceed the stack. On the river, a missed draw is no pair. "
                            + "After a raise this round, or with a short stack, hands marked Raise just call. "
                            + "If you raise their bet, they don't re-raise; they call with any hand they don't fold."))
                            .font(GT.body(12.5)).foregroundStyle(GT.onFeltSecondary)
                            .lineSpacing(GT.Typography.bodyLineSpacing)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(language.text(
                        "프리플랍은 이 표와 별개예요. 상대가 그 자리에서 오픈하는 패로 시작하고, "
                        + "내 3벳에 콜하면 3벳에 콜하는 패로 좁혀요. "
                        + "폴드했을 때는 패를 따로 추정하지 않아요.",
                        "Preflop doesn't use this table. It starts from the hands that seat opens. "
                        + "If they call your 3-bet, it narrows to the hands that call one. "
                        + "After a fold, nothing is estimated."))
                        .font(GT.body(12.5)).foregroundStyle(GT.onFeltSecondary)
                        .lineSpacing(GT.Typography.bodyLineSpacing)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(language.text("실제 플레이어는 같은 패로도 행동을 섞을 수 있어요. 이 표는 연습용 상대의 고정된 규칙이에요.",
                                       "Real players can mix it up with the same hand. These are fixed rules for a practice opponent."))
                        .font(GT.body(12.5)).foregroundStyle(GT.onFeltSecondary)
                        .lineSpacing(GT.Typography.bodyLineSpacing)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .gtContentEdge()
            }
            .background(FeltBackground())
            .gtChrome(leading: { ChromeButton.close(onClose) })
            .gtSheetSurface()
        }
    }

    private var rangeSummary: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel(text: language.text("지금 상대 레인지", "Opponent's range now"))
            Text(language.text("\(hand.villainCombos.count)콤보", "\(hand.villainCombos.count) combos"))
                .font(GT.title(28).monospacedDigit()).foregroundStyle(GT.onFelt)
            Text(language.text(
                "\(hand.villainSeat.rawValue) 오픈 레인지에서 내 카드와 공개된 보드를 빼고, "
                + "지금까지 본 상대 행동과 맞는 조합만 남긴 수예요. "
                + "단, 프리플랍에서 내 3벳에 상대가 폴드했다면 폴드 직전의 레인지를 유지해요.",
                "This seat's opening hands, minus your cards and the board, that fit their actions so far. "
                + "If they folded to your preflop 3-bet, the range from before the fold stays."))
                .font(GT.body(14)).foregroundStyle(GT.onFeltSecondary)
                .lineSpacing(GT.Typography.bodyLineSpacing)
                .fixedSize(horizontal: false, vertical: true)
        }
        .gtInset(GT.Space.card, firstText: .semibold(13))
        .frame(maxWidth: .infinity, alignment: .leading)
        .gtPanel()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("table-policy-range-summary")
    }

    private func policySection(title: String,
                               action: @escaping (MadeHand) -> String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel(text: title)
            VStack(spacing: 0) {
                ForEach(Array(MadeHand.allCases.enumerated()), id: \.element.rawValue) { index, bucket in
                    HStack(spacing: 12) {
                        Text(DrillTerms.madeHand(bucket, in: language))
                            .font(GT.body(14)).foregroundStyle(GT.onFelt)
                        Spacer(minLength: 12)
                        Text(action(bucket))
                            .font(GT.semibold(14)).foregroundStyle(GT.mint)
                            .multilineTextAlignment(.trailing)
                    }
                    .padding(.vertical, 11)
                    .accessibilityElement(children: .combine)
                    if index < MadeHand.allCases.count - 1 {
                        Divider().overlay(GT.hairlineFelt)
                    }
                }
            }
            .padding(.horizontal, GT.Space.card)
            .gtPanel()
        }
    }
}
