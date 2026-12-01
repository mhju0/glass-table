// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import SwiftUI
import GlassTableDrills
import GlassTableEngine

struct FreePlayQuestReviewNotice: ViewModifier {
    @Environment(\.learningLanguage) private var language
    @Binding var isPresented: Bool
    var onQuest: (() -> Void)? = nil
    let onReview: () -> Void

    func body(content: Content) -> some View {
        content.alert(language.text("돌아보기에 퀘스트 답이 나와요", "Review reveals the quest answer"),
                      isPresented: $isPresented) {
            if let onQuest {
                Button(language.text("퀘스트 풀기", "Try the quest"), action: onQuest)
            }
            Button(language.text("돌아보기 계속", "Continue to review"), action: onReview)
            Button(language.text("취소", "Cancel"), role: .cancel) {}
        } message: {
            Text(language.text("돌아보기를 열면 이 핸드의 퀘스트는 건너뛰어요.",
                               "Opening review skips the quest for this hand."))
        }
    }
}

struct FreePlayQuestSheet: View {
    @Environment(\.learningLanguage) private var language
    @Environment(ProgressionModel.self) private var model
    let question: FreePlayQuestQuestion?
    let onJoin: () -> Void
    let onAnswer: (Int?) -> Void
    let onClose: () -> Void

    private var quest: FreePlayQuest? { model.state.freePlayQuest }
    private var saveBlocked: Bool { model.saveError != nil }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: GT.Space.section) {
                Text(language.text("쇼다운 족보 읽기", "Read the showdown"))
                    .font(GT.title(28)).accessibilityAddTraits(.isHeader)
                if let quest {
                    Text(language.text("맞힌 횟수 \(quest.correct)/2", "Correct answers \(quest.correct)/2"))
                        .font(GT.semibold(16).monospacedDigit())
                        .accessibilityIdentifier("free-quest-progress")
                    if let response = quest.response, let question, let answer = response.category {
                        let right = answer == question.hand.category
                        Text(right ? language.text("맞혔어요.", "You got it.")
                             : language.text("가장 높은 족보를 확인해 보세요.", "Here’s the best hand you could make."))
                            .font(GT.body(16)).accessibilityIdentifier("free-quest-feedback")
                        Text(DrillTerms.hand(question.hand, in: language)).font(GT.title(20))
                        FreePlayCardRow(cards: bestFiveCards(question.board + question.hole))
                    } else if quest.isComplete {
                        Text(language.text("퀘스트를 마쳤어요.", "Quest complete.")).font(GT.body(16))
                    } else if quest.response != nil {
                        Text(language.text("이 핸드는 건너뛰었어요.", "You skipped this hand.")).font(GT.body(16))
                    } else if let question {
                        Text(language.text("내 카드와 공용 카드로 만들 수 있는 가장 높은 족보는 무엇인가요?",
                                           "What is the best hand you can make with your cards and the board?"))
                            .font(GT.body(16))
                        labeledCards(language.text("공용 카드", "Community cards"), question.board)
                        labeledCards(language.text("내 카드", "Your cards"), question.hole)
                        VStack(spacing: GT.Space.compact) {
                            ForEach(question.choices, id: \.self) { choice in
                                SecondaryCTAButton(title: FreeTableWords.handCategory(choice, language: language)) { onAnswer(choice) }
                                    .accessibilityIdentifier("free-quest-choice-\(choice)")
                                    .disabled(saveBlocked)
                            }
                        }
                    } else {
                        Text(language.text("쇼다운까지 간 핸드에서 내 패의 족보를 골라 보세요.",
                                           "After you reach a showdown, name the best hand you made.")).font(GT.body(16))
                    }
                } else {
                    Text(language.text("쇼다운에서 내 패의 족보를 두 번 맞혀 보세요. 핸드의 승패는 상관없어요.",
                                       "Name your best hand at two showdowns. Your answer counts whether you win or lose."))
                        .font(GT.body(16))
                    Text(language.text("평소처럼 플레이하세요. 돌아보기에서 정답을 먼저 본 핸드는 건너뛰어요.",
                                       "Play each hand as usual. If you review a hand first, the quest skips that hand."))
                        .font(GT.body(16)).foregroundStyle(GT.inkSecondary)
                }
            }
            .foregroundStyle(GT.ink)
            .padding(GT.Space.edge).padding(.top, GT.Space.related)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityIdentifier("free-quest-content")
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: GT.Space.compact) {
                if quest == nil {
                    PrimaryCTAButton(title: language.text("퀘스트 시작", "Join quest"), action: onJoin)
                        .accessibilityIdentifier("free-quest-join").disabled(saveBlocked)
                } else if quest?.isComplete == false, quest?.response == nil, question != nil {
                    SecondaryCTAButton(title: language.text("이 핸드 건너뛰기", "Skip this hand")) { onAnswer(nil) }
                        .accessibilityIdentifier("free-quest-skip").disabled(saveBlocked)
                }
                SecondaryCTAButton(title: language.text("닫기", "Close"), action: onClose)
                    .accessibilityIdentifier("free-progress-close")
            }
            .padding(.horizontal, GT.Space.edge).padding(.vertical, GT.Space.compact)
            .background(GT.felt)
        }
        .background(FeltBackground())
        .modifier(ProgressSaveNotice())
    }

    private func labeledCards(_ label: String, _ cards: [Card]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(GT.semibold(13)).foregroundStyle(GT.inkSecondary)
            FreePlayCardRow(cards: cards)
        }
    }
}

struct FreePotBreakdown: View {
    @Environment(\.learningLanguage) private var language
    let review: PracticeTableReview

    var body: some View {
        let winners = review.payouts.indices.filter { review.payouts[$0] > 0 }
        DisclosureGroup(language.text("팟 내역", "Pot breakdown")) {
            let pots = review.displayedPots
            ForEach(pots.indices, id: \.self) { index in
                let pot = pots[index]
                let names = pot.winners.map(seatName).joined(separator: ", ")
                let label = index == 0 ? language.text("메인 팟", "Main pot")
                    : language.text("사이드 팟 \(index)", "Side pot \(index)")
                Text(language.text("\(label) \(pot.amount)칩 · \(names)", "\(label) \(pot.amount) chips · \(names)"))
                    .font(GT.body(14)).fixedSize(horizontal: false, vertical: true)
                if review.splitUsesBoard(pot) {
                    Text(language.text("공용 카드 다섯 장으로 무승부예요.", "The winners play the five shared cards."))
                        .font(GT.body(14)).fixedSize(horizontal: false, vertical: true)
                }
            }
            ForEach(review.refunds.indices.filter { review.refunds[$0] > 0 }, id: \.self) { seat in
                let amount = review.refunds[seat]
                Text(language.text("\(seatName(seat)) · \(amount)칩 반환", "\(seatName(seat)) · \(amount) chips returned"))
                    .font(GT.body(14)).fixedSize(horizontal: false, vertical: true)
            }
            ForEach(winners, id: \.self) { seat in
                Text(winnerLine(seat))
                    .font(GT.body(14)).fixedSize(horizontal: false, vertical: true)
            }
        }
        .font(GT.semibold(14)).foregroundStyle(GT.inkSecondary)
        .accessibilityIdentifier("free-pot-breakdown")
    }

    private func seatName(_ seat: Int) -> String {
        FreeTableWords.seatName(seat, language: language)
    }

    private func winnerLine(_ seat: Int) -> String {
        let name = seatName(seat)
        // Net and pot differ by the winner's own chips. Saying so keeps the headline,
        // the seat and this line from reading as three different results.
        let own = review.payouts[seat] - (review.endingStacks[seat] - review.startingStacks[seat])
        let pot = own > 0
            ? language.text("팟 \(review.payouts[seat])칩 (낸 칩 \(own) 포함)",
                            "won \(review.payouts[seat]) chips (\(own) their own)")
            : language.text("팟 \(review.payouts[seat])칩", "won \(review.payouts[seat]) chips")
        guard FreeTableView.wentToShowdown(review), review.board.count == 5,
              let cards = Card.parse((review.holeCards[seat] + review.board).joined()) else {
            return "\(name) · \(pot)"
        }
        let brief = bestHand(cards)
        let hand = DrillTerms.hand(brief, in: language)
        // Same named hand on both sides means the side cards decided it. Without this
        // the line gives no reason one pair beat the other.
        let rivals = Set(review.pots.filter { $0.winners.contains(seat) }.flatMap(\.eligibleSeats))
            .subtracting(review.pots.flatMap(\.winners))
        let kicker = rivals.contains { rival in
            guard let theirs = Card.parse((review.holeCards[rival] + review.board).joined()) else { return false }
            let other = bestHand(theirs)
            return other.category == brief.category && other.topRank == brief.topRank
        }
        return "\(name) · \(pot) · \(hand)"
            + (kicker ? language.text(" · 나머지 카드(키커)가 더 높아요", " · higher side card (kicker)") : "")
    }
}

struct FreePlayReviewSheet: View {
    @Environment(\.learningLanguage) private var language
    let table: PracticeTableState
    let review: PracticeTableReview
    let onNext: (() -> Void)?
    let onDetail: () -> Void
    var returnsToArchive = false
    let onClose: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: GT.Space.section) {
                Text(language.text("핸드 돌아보기", "Hand review"))
                    .font(GT.title(24)).accessibilityAddTraits(.isHeader)
                if let moment = FreeHandReviewHighlight.pick(from: PracticeHandCoach.steps(for: table)) {
                    FreeHandReviewHighlight(table: table, step: moment)
                }
                SecondaryCTAButton(title: language.text("모든 선택 보기", "View all decisions"), action: onDetail)
                    .accessibilityIdentifier("free-review-decisions")
                let net = review.endingStacks[0] - review.startingStacks[0]
                let delta = net > 0 ? "+\(net)" : "\(net)"
                Text(language.text("내 칩 \(delta)", "Your chips \(delta)"))
                    .font(GT.semibold(16).monospacedDigit())
                FreePotBreakdown(review: review)
                if let showdown = review.bestFiveShowdownPair,
                   review.holeCards.indices.contains(showdown.winner),
                   let cards = Card.parse((review.holeCards[showdown.winner] + review.board).joined()), cards.count == 7 {
                    let seat = FreeTableWords.seatName(showdown.winner, language: language)
                    let owner = showdown.winner == 0 ? "내" : "\(seat)의"
                    Text(language.text("\(owner) 가장 좋은 다섯 장", "\(seat) · Best five cards"))
                        .font(GT.semibold(16))
                    FreePlayCardRow(cards: bestFiveCards(cards))
                    Text(DrillTerms.hand(bestHand(cards), in: language)).font(GT.body(16))
                } else {
                    Text(language.text("쇼다운에서 비교할 카드가 없어요.",
                                       "There were no showdown cards to compare.")).font(GT.body(16))
                }
            }
            .foregroundStyle(GT.ink)
            .padding(GT.Space.edge).padding(.top, GT.Space.related)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityIdentifier("free-review-content")
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: GT.Space.compact) {
                if let onNext {
                    PrimaryCTAButton(title: language.text("다음 핸드", "Next hand"), action: onNext)
                        .accessibilityIdentifier("free-review-next-hand")
                }
                let back = returnsToArchive ? language.text("게임 기록으로 돌아가기", "Back to game review")
                    : language.text("결과로 돌아가기", "Back to result")
                SecondaryCTAButton(title: back, action: onClose)
                    .accessibilityIdentifier("free-progress-close")
            }
            .padding(.horizontal, GT.Space.edge).padding(.vertical, GT.Space.compact)
            .background(GT.felt)
        }
        .background(FeltBackground())
    }
}

private struct FreePlayCardRow: View {
    let cards: [Card]

    var body: some View {
        HStack(spacing: 6) {
            ForEach(cards, id: \.self) { PlayingCardView(card: $0, size: 43) }
        }
    }
}
