// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import SwiftUI
import GlassTableDrills

/// Reopens a skill's explanation from a graded question: what it is, why it matters,
/// how to work it out, and a worked example on a different spot. It defines the
/// skill and never touches the current question, so opening it is not help.
struct ConceptExplainView: View {
    @Environment(\.learningLanguage) private var language
    let concept: Concept
    let onClose: () -> Void
    @State private var chartPrimerExpanded = true
    @State private var notationExpanded = false

    var body: some View {
        let intro = ConceptIntroduction.make(concept, language: language)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(intro.title).font(GT.title(26)).foregroundStyle(GT.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    if concept == .defend { DefendChartPrimer(expanded: $chartPrimerExpanded) }
                    if concept == .combos { CombinationExampleView() }
                    section(language.text("왜 중요할까요", "Why it matters"), intro.why)
                    section(language.text("이렇게 풀어요", "How to work it out"), intro.how)
                    section(language.text("예시", "Example"), Self.ruleExample(concept, language: language))
                        .accessibilityIdentifier("explain-rule-example")
                    if let note = Self.notationNote(concept, language: language) {
                        DisclosureGroup(isExpanded: $notationExpanded) {
                            Text(note).font(GT.body(16)).foregroundStyle(GT.inkSecondary)
                                .lineSpacing(GT.Typography.bodyLineSpacing)
                                .fixedSize(horizontal: false, vertical: true)
                        } label: {
                            Text(language.text("표기 더 보기", "More about notation"))
                        }
                        .gtDisclosure(inPanel: true)
                        .gtPanel()
                    }
                    if concept == .rfi || concept == .rangeNotation { LessonChartPrimer() }
                }
                .gtContentEdge()
            }
            .background(FeltBackground())
            .gtChrome(leading: { ChromeButton.close(onClose) })
            .gtSheetSurface()
        }
        .accessibilityIdentifier("concept-explain")
    }

    private func section(_ label: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionLabel(text: label, onDark: false)
            Text(text).font(GT.body(16)).foregroundStyle(GT.ink)
                .lineSpacing(GT.Typography.bodyLineSpacing)
                .fixedSize(horizontal: false, vertical: true)
        }
        .gtInset(GT.Space.card, firstText: .semibold(13))
        .frame(maxWidth: .infinity, alignment: .leading)
        .gtPanel()
    }

    static func ruleExample(_ concept: Concept, language: LearningLanguage) -> String {
        switch concept {
        case .showdown:
            return language.text(
                "내 카드가 A♠ K♦, 공용 카드가 K♣ 7♥ 7♦ 4♠ 2♣면 K와 7로 투 페어예요. 상대가 Q♠ Q♥면 Q와 7로 투 페어라서 내가 이겨요.",
                "You hold A♠ K♦ and the board is K♣ 7♥ 7♦ 4♠ 2♣: kings and sevens. Q♠ Q♥ makes queens and sevens, so you win.")
        case .potMath:
            return language.text(
                "스몰 블라인드 1칩, 빅 블라인드 2칩이 있고 한 사람이 6칩을 내면 팟은 1 + 2 + 6 = 9칩이에요. 다음 사람이 포기해도 9칩 그대로예요.",
                "The blinds are 1 and 2 chips. One player puts in 6, so the pot is 1 + 2 + 6 = 9 chips. If the next player folds, it's still 9.")
        case .position:
            return language.text(
                "공용 카드가 나오기 전에는 빅 블라인드가 마지막에 행동해요. 나온 뒤에는 딜러 왼쪽에서 아직 참여 중인 자리부터 행동해요.",
                "Before any shared cards, the big blind acts last. Once they appear, the first active seat to the left of the dealer starts.")
        case .combos:
            return language.text(
                "AK는 A 네 장 × K 네 장 = 16콤보예요. 공용 카드에 A가 한 장 보이면 남은 A가 세 장이라 3 × 4 = 12콤보로 줄어들어요.",
                "AK is 4 aces × 4 kings = 16 combos. If one ace is among the shared cards, three aces remain, so 3 × 4 = 12 combos.")
        case .potOdds:
            return language.text(
                "팟이 10칩이고 상대가 3칩을 걸면 콜은 3칩이에요. 콜한 뒤의 전체 팟은 10 + 3 + 3 = 16칩이라서 3 ÷ 16 = 약 19%예요.",
                "The pot is 10 and they bet 3, so a call costs 3. After you call, the pot is 10 + 3 + 3 = 16, and 3 ÷ 16 is about 19%.")
        case .outs:
            return language.text(
                "같은 무늬 네 장으로 플러시를 기다리면 그 무늬는 13 − 4 = 9장 남아요. 그중 상대에게 더 좋은 패를 만들어 주는 카드가 있으면 빼요.",
                "With four of one suit, 13 − 4 = 9 cards of it are left for your flush. Drop any that give your opponent a better hand.")
        case .equitySense:
            return language.text(
                "공용 카드가 나오기 전에 AA와 KK가 끝까지 가면 AA가 약 82% 이겨요. 정확한 숫자보다 ‘80% 안팎’처럼 어림해 보세요.",
                "From preflop to the end, AA beats KK about 82% of the time. Think “around 80%” rather than an exact number.")
        case .evCall:
            return language.text(
                "이기면 9bb를 얻고 지면 3bb를 잃는 콜이에요. 이길 확률이 30%라면 평균은 0.3 × 9 − 0.7 × 3 = +0.6bb예요.",
                "Your call wins 9bb or loses 3bb. If you win 30% of the time, the average result is 0.3 × 9 − 0.7 × 3 = +0.6bb.")
        case .callFold:
            return language.text(
                "콜에 필요한 승률이 25%일 때, 이길 가능성이 35%면 콜하고 20%면 포기해요.",
                "If the call needs 25%, call with a 35% chance of winning and fold with 20%.")
        case .rangeNotation:
            return language.text(
                "AKs는 같은 무늬 4콤보, AKo는 다른 무늬 12콤보, KK는 6콤보예요. 99+는 99, TT, JJ, QQ, KK, AA를 모두 뜻해요.",
                "AKs is 4 suited combos, AKo is 12 offsuit combos and KK is 6 combos. 99+ means 99, TT, JJ, QQ, KK and AA.")
        case .rfi:
            return language.text(
                "여덟 명이 앉은 테이블에서 첫 자리는 뒤에 일곱 명이 남아서 좁게 오픈해요. 딜러는 뒤에 두 명만 남아서 더 넓게 오픈해요.",
                "With eight players, the first seat has seven behind and opens few hands. The dealer has two and opens more.")
        case .rangeRead:
            return language.text(
                "상대가 AK를 들고 있을 수 있어요. 그런데 공용 카드에 K가 한 장 있으면, AK는 16콤보가 아니라 4 × 3 = 12콤보만 남아요.",
                "Suppose the opponent can hold AK and one king is among the shared cards. AK is then 4 × 3 = 12 combos, not 16.")
        case .hitFrequency:
            return language.text(
                "상대 레인지가 AK와 QJ뿐이고 플랍이 K♠ 7♦ 2♣라고 해 봐요. AK 12콤보는 페어를 만들었고, QJ 16콤보는 만들지 못했어요. 그래서 12 ÷ 28 = 약 43%예요.",
                "Say the range is only AK and QJ and the flop is K♠ 7♦ 2♣. The 12 AK combos made a pair, the 16 QJ combos did not. 12 ÷ 28 is about 43%.")
        case .rangeAdvantage:
            return language.text(
                "A가 가장 높은 보드는 먼저 올린 쪽에 유리해요. 그쪽에 A가 더 많거든요. 그래서 평균 승률도 50 대 50에서 그쪽으로 기울어요.",
                "An ace-high board favors the first raiser, who holds more aces. So the average win rate tilts from 50-50 in their favor.")
        case .evLoss:
            return language.text(
                "콜의 평균값이 −0.5bb이고 폴드가 0bb라면, 폴드가 가장 나은 선택이에요. 이때 콜을 고르면 0.5bb만큼을 놓친 셈이에요.",
                "If calling averages −0.5bb and folding is 0bb, folding is the best choice. Choosing to call gives up 0.5bb.")
        case .actionRead:
            return language.text(
                "상대 패의 40%가 페어 이상이라고 해 봐요. 페어 이상이면 항상 벳하고 나머지는 절반만 벳한다면, 벳 뒤에는 40 ÷ (40 + 30) = 약 57%가 페어 이상이에요.",
                "Say 40% of their hands are a pair or better. They bet all of those and half of the rest. After a bet, 40 ÷ (40 + 30) = about 57% are a pair or better.")
        case .defend:
            return language.text(
                "좁게 오픈하는 첫 자리에는 더 좋은 카드로만 대응해요. 넓게 오픈하는 딜러에게는 더 많은 카드로 대응할 수 있어요.",
                "The first seat opens few hands, so answer only with strong ones. The dealer opens many, so answer with more.")
        case .mdf:
            return language.text(
                "팟 10bb에 상대가 5bb를 걸면, 내 레인지의 10 ÷ (10 + 5) = 약 67%는 계속해야 해요.",
                "If they bet 5bb into 10bb, continue with 10 ÷ (10 + 5), about 67% of your hands.")
        }
    }

    static func notationNote(_ concept: Concept, language: LearningLanguage) -> String? {
        switch concept {
        case .combos, .rangeNotation, .rfi, .defend, .rangeRead, .hitFrequency,
             .rangeAdvantage, .actionRead:
            // One code per line, each short enough to stay on one line in both languages.
            return language.text(
                "K6s는 무늬가 같은 K와 6이에요.\ns는 스페이드가 아니라 같은 무늬라는 뜻이에요.\nK6o는 무늬가 다른 K와 6이에요.\nKK는 K 두 장, 페어예요.\n99+는 99 이상의 모든 페어예요.",
                "K6s is a K and a 6 of the same suit.\nThe s means suited, not spades.\nK6o is a K and a 6 of different suits.\nKK is a pair of kings.\n99+ means every pair from 99 up.")
        case .potOdds, .mdf, .callFold, .evCall, .evLoss:
            return language.text("1bb는 빅 블라인드만큼의 칩이에요.",
                                 "1bb is one big blind's worth of chips.")
        case .showdown, .potMath, .position, .outs, .equitySense:
            return nil
        }
    }
}
