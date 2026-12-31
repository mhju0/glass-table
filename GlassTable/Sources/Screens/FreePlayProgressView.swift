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
                               "If you open review, this hand's quest is skipped."))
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
                             : language.text("가장 높은 족보를 확인해 보세요.", "Here's the best hand you could make."))
                            .font(GT.body(16)).accessibilityIdentifier("free-quest-feedback")
                        Text(DrillTerms.hand(question.hand, in: language)).font(GT.title(20))
                        FeltCardStack(regions: [(title: language.text("내 가장 좋은 다섯 장", "Your best five cards"),
                                                 cards: bestFiveCards(question.board + question.hole))])
                    } else if quest.isComplete {
                        Text(language.text("퀘스트를 마쳤어요.", "Quest complete.")).font(GT.body(16))
                    } else if quest.response != nil {
                        Text(language.text("이 핸드는 건너뛰었어요.", "You skipped this hand.")).font(GT.body(16))
                    } else if let question {
                        Text(language.text("내 카드와 공용 카드로 만들 수 있는 가장 높은 족보는 무엇인가요?",
                                           "What is the best hand you can make with your cards and the shared ones?"))
                            .font(GT.body(16))
                        FeltCardStack(regions: [
                            (title: language.text("공용 카드", "Shared cards"), cards: question.board),
                            (title: language.text("내 카드", "Your cards"), cards: question.hole.highCardFirst),
                        ])
                        VStack(spacing: GT.Space.compact) {
                            ForEach(question.choices, id: \.self) { choice in
                                SecondaryCTAButton(title: FreeTableWords.handCategory(choice, language: language)) { onAnswer(choice) }
                                    .accessibilityIdentifier("free-quest-choice-\(choice)")
                                    .disabled(saveBlocked)
                            }
                        }
                    } else {
                        Text(language.text("쇼다운까지 간 핸드에서 내 족보를 골라 보세요.",
                                           "After a showdown, name your best hand.")).font(GT.body(16))
                    }
                } else {
                    Text(language.text("쇼다운에서 내 패의 족보를 두 번 맞혀 보세요. 핸드의 승패는 상관없어요.",
                                       "Name your best hand at two showdowns. Winning or losing doesn't matter."))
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
                    PrimaryCTAButton(title: language.text("퀘스트 시작", "Start quest"), action: onJoin)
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
        .scrollsWithoutPressing()
    }
}

struct FreePotBreakdown: View {
    @Environment(\.learningLanguage) private var language
    let review: PracticeTableReview
    /// Held by the result dock, which measures itself with a second copy of its content.
    var isExpanded: Binding<Bool>?
    @State private var opened = false

    /// A single pot with one winner says nothing the result has not said already. Most hands
    /// end with folds and the last bet coming back, so that alone does not count.
    static func explains(_ review: PracticeTableReview) -> Bool {
        review.displayedPots.count > 1 || review.pots.contains { $0.winners.count > 1 }
            || (FreeTableView.wentToShowdown(review) && review.refunds.contains { $0 > 0 })
    }

    var body: some View {
        let winners = review.payouts.indices.filter { review.payouts[$0] > 0 }
        DisclosureGroup(language.text("팟 내역", "Pot breakdown"), isExpanded: isExpanded ?? $opened) {
            VStack(alignment: .leading, spacing: 4) {
                let pots = review.displayedPots
                ForEach(pots.indices, id: \.self) { index in
                    let pot = pots[index]
                    let names = pot.winners.map(seatName).joined(separator: ", ")
                    let label = index == 0 ? language.text("메인 팟", "Main pot")
                        : language.text("사이드 팟 \(index)", "Side pot \(index)")
                    Text(language.text("\(label) \(pot.amount)칩 · \(names)",
                                       "\(label) \(DrillTerms.count(pot.amount, " chips")) · \(names)"))
                    if review.splitUsesBoard(pot) {
                        Text(language.text("공용 카드 다섯 장으로 무승부예요.", "It's a tie on the five shared cards."))
                    }
                }
                ForEach(review.refunds.indices.filter { review.refunds[$0] > 0 }, id: \.self) { seat in
                    let amount = review.refunds[seat]
                    Text(language.text("\(seatName(seat)) · \(amount)칩 반환",
                                       "\(seatName(seat)) · \(DrillTerms.count(amount, " chips")) returned"))
                }
                ForEach(winners, id: \.self) { seat in
                    Text(winnerLine(seat))
                }
            }
            .font(GT.body(14)).foregroundStyle(GT.inkSecondary)
            .fixedSize(horizontal: false, vertical: true)
        }
        .gtDisclosure()
        .accessibilityIdentifier("free-pot-breakdown")
    }

    private func seatName(_ seat: Int) -> String {
        FreeTableWords.seatName(seat, language: language)
    }

    private func winnerLine(_ seat: Int) -> String {
        var hand: HandBrief?
        if FreeTableView.wentToShowdown(review), review.board.count == 5,
           let cards = Card.parse((review.holeCards[seat] + review.board).joined()), cards.count == 7 {
            hand = bestHand(cards)
        }
        return Self.winnerLine(seat, paid: review.contributions[seat], won: review.payouts[seat], hand: hand, in: language)
    }

    /// The lines above name chips. With the word twice in this one, English took a line more.
    static func winnerLine(_ seat: Int, paid: Int, won: Int, hand: HandBrief?, in language: LearningLanguage) -> String {
        [FreeTableWords.seatName(seat, language: language),
         language.text("낸 칩 \(paid) · 받은 팟 \(won)", "Paid \(paid) · Won \(won)"),
         hand.map { DrillTerms.hand($0, in: language) }]
            .compactMap { $0 }.joined(separator: " · ")
    }
}

struct FreePlayReviewSheet: View {
    @Environment(\.learningLanguage) private var language
    let table: PracticeTableState
    let review: PracticeTableReview
    let onNext: (() -> Void)?
    let onDetail: () -> Void
    /// Opened from a list of hands rather than from the table's result.
    var returnsToList = false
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
                let net = FreeTableWords.net(review.endingStacks[0] - review.startingStacks[0], language: language)
                Text(language.text("이 핸드에서 \(net)", "This hand: \(net)"))
                    .font(GT.semibold(16).monospacedDigit())
                FreePotBreakdown(review: review)
                if let showdown = review.bestFiveShowdownPair,
                   review.holeCards.indices.contains(showdown.winner),
                   let cards = Card.parse((review.board + review.holeCards[showdown.winner]).joined()), cards.count == 7 {
                    let seat = FreeTableWords.seatName(showdown.winner, language: language)
                    let owner = showdown.winner == 0 ? "내" : "\(seat)의"
                    let hand = DrillTerms.hand(bestHand(cards), in: language)
                    FeltCardStack(regions: [(
                        title: language.text("\(owner) 가장 좋은 다섯 장 · \(hand)",
                                             (showdown.winner == 0 ? "Your best five" : "\(seat)'s best five") + " · \(hand)"),
                        cards: bestFiveCards(cards))])
                } else {
                    Text(language.text("쇼다운에서 비교할 카드가 없어요.",
                                       "No showdown cards to compare.")).font(GT.body(16))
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
                let back = returnsToList ? language.text("목록으로 돌아가기", "Back to the list")
                    : language.text("결과로 돌아가기", "Back to result")
                SecondaryCTAButton(title: back, action: onClose)
                    .accessibilityIdentifier("free-progress-close")
            }
            .padding(.horizontal, GT.Space.edge).padding(.vertical, GT.Space.compact)
            .background(GT.felt)
        }
        .background(FeltBackground())
        .scrollsWithoutPressing()
    }
}
