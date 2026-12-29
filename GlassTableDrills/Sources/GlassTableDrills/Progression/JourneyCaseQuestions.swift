// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import GlassTableEngine

extension JourneyCaseContent {
    static func worked(_ id: String, _ deal: Deal, revised: Bool) -> TableCourseActivity {
        if revised, id == "S2-example" {
            return MasteryCourseContent.scenario(id, Copy("플랍까지 낸 칩 따라가기", "Follow the chips to the flop"),
                Copy("예를 들어 프리플랍 뒤 팟이 15이고 플랍에서 4를 벳해 콜을 받았다고 해 봐요.",
                     "Suppose the preflop pot is 15 and a flop bet of 4 gets called."),
                [], answer: 0,
                Copy("벳 4와 콜 4를 모두 더해요. 플랍 뒤 팟은 15 + 4 + 4 = 23이에요.",
                     "Add the bet of 4 and the call of 4. The pot after the flop is 15 + 4 + 4 = 23."),
                evidence: deal.evidence(3), example: true)
        }
        return MasteryCourseContent.scenario(id, Copy("플랍까지 낸 칩 따라가기", "Follow the chips to the flop"),
            deal.streets, [], answer: 0,
            Copy("두 사람이 프리플랍에 낸 칩에 폴드한 스몰 블라인드의 1을 더해요. 플랍에서 벳과 콜이 나왔다면 그 두 금액도 더해야 해요.",
                 "Add the two preflop totals and the folded small blind's 1. If the flop was bet and called, add both of those amounts too."),
            evidence: deal.evidence(3, rows: deal.potHistory), example: true)
    }

    static func early(_ id: String, _ deal: Deal, revised: Bool = false) -> TableCourseActivity {
        if revised, id == "R6-01" {
            return MasteryCourseContent.scenario(id, Copy("최소 오픈 금액", "Minimum opening raise"),
                Copy("블라인드는 1/2이고 아직 레이즈는 없어요. 칩이 충분할 때 첫 레이즈의 최소 총액은?",
                     "Blinds are 1/2 with no raise yet. With enough chips, what's the smallest first raise in total?"),
                ["4", "3", "8"].map(same), answer: 0,
                Copy("빅 블라인드 2에 최소 2를 더해 총 4예요.", "The big blind of 2 plus at least 2 makes 4."),
                evidence: deal.evidence(0))
        }
        if revised, id == "S2-01" {
            return MasteryCourseContent.scenario(id, Copy("플랍 뒤 팟", "Pot after the flop"),
                Copy("프리플랍 뒤 팟은 15예요. 플랍에서 6을 벳해 콜을 받으면 팟에 칩이 몇 개일까요?",
                     "The preflop pot is 15. A flop bet of 6 gets called. How many chips are in the pot now?"),
                [deal.turnPot, deal.preflopPot + deal.flopBet, deal.preflopPot].map { same(String($0)) }, answer: 0,
                Copy("벳과 콜을 모두 더해요. 15 + 6 + 6 = 27이에요.", "Count both payments. 15 + 6 + 6 = 27."),
                evidence: deal.evidence(0))
        }
        switch deal.task {
        case .position:
            return MasteryCourseContent.scenario(id, Copy("플랍 이후 누가 나중에 행동할까요?", "Who acts last after the flop?"),
                Copy("1/2 블라인드에서 버튼이 \(KO.instrumental(deal.open)) 오픈했고 빅 블라인드만 콜했어요. 플랍에서 내 차례는 상대보다 빠를까요, 늦을까요?",
                     "At 1/2 the button opened to \(deal.open), and only the big blind called. On the flop, do you act before or after your opponent?"),
                [Copy("상대보다 먼저", "Before your opponent"), Copy("상대보다 나중에", "After your opponent"),
                 Copy("플랍 무늬에 따라 달라요", "It depends on the flop suits")],
                answer: deal.onButton ? 1 : 0,
                Copy("둘이 남으면 버튼보다 빅 블라인드가 먼저예요. 새 공용 카드가 나와도 차례는 그대로예요.",
                     "With two left, the big blind acts before the button. New shared cards don't change it."), evidence: deal.evidence(0))
        case .match:
            let cost = deal.open - 2
            let options = [deal.open, 2, cost].map { same("\($0)") }
            return MasteryCourseContent.scenario(id, Copy("빅 블라인드의 콜 금액", "Price the big blind's call"),
                Copy("블라인드는 1/2예요. 버튼이 \(KO.instrumental(deal.open)) 오픈했고 다른 사람은 폴드했어요. 빅 블라인드가 콜하려면 칩을 몇 개 더 내야 할까요?",
                     "Blinds are 1/2. The button opens to \(deal.open) and everyone else folds. How many more chips does the big blind need to call?"),
                options, answer: 2,
                Copy("총 \(deal.open)에 맞춰요. 이미 낸 빅 블라인드 2를 빼면 \(KO.copula(cost))",
                     "Match the total of \(deal.open). Subtract the big blind's 2 already posted, leaving \(cost)."),
                evidence: deal.evidence(0))
        case .legal:
            return MasteryCourseContent.scenario(id, Copy("규칙에 맞는 오픈 총액", "A legal opening raise"),
                Copy("1/2 블라인드에서 아무도 레이즈하지 않았어요. 버튼은 선택지에 나온 금액을 모두 낼 수 있어요. 아래 총액 중 규칙에 맞는 정식 레이즈는?",
                     "Blinds are 1/2, with no raise yet. The button can afford every total listed. Which is a legal full opening raise?"),
                [same("\(deal.open)"), same("3"), same("2")], answer: 0,
                Copy("최소 총액은 빅 블라인드에 2를 더한 4예요. \(KO.topic(deal.open)) 4 이상이에요. 규칙에 맞는지만 따져요.",
                     "The smallest raise is 4: the big blind plus 2. \(deal.open) is enough. This only checks the rules."),
                evidence: deal.evidence(0))
        }
    }

    static func range(_ id: String, _ deal: Deal) -> TableCourseActivity {
        if deal.open >= 7 && !id.hasPrefix("JR-") {
            return filterRange(id, deal)
        }
        let possible = MasteryCourseContent.cardNames(deal.opponent)
        let blockedByFlop = MasteryCourseContent.cardNames([deal.opponent[0], deal.flop[1]])
        let blockedByHero = MasteryCourseContent.cardNames([deal.hero[0], deal.opponent[1]])
        let options = arranged([same(possible), same(blockedByFlop), same(blockedByHero)], rotate: deal.open % 3)
        return MasteryCourseContent.scenario(id, Copy("상대 레인지에서 가능한 조합", "Which combo is possible?"),
            Copy("플랍에서 상대 패는 아직 몰라요. 아래 후보 중 보이는 카드와 겹치지 않는 조합은?",
                 "You can't see their hand on the flop. Which combo uses no visible card?"),
            options.values, answer: options.firstIndex,
            Copy("플랍과 내 카드에 이미 있는 카드는 상대가 들 수 없어요. 남은 후보는 가능한 예일 뿐, 상대 패가 확정된 것은 아니에요.",
                 "A card on the flop or in your hand cannot be in the opponent's hand. The remaining combo is just one possibility."),
            evidence: deal.evidence(3))
    }

    private static func filterRange(_ id: String, _ deal: Deal) -> TableCourseActivity {
        let visible = Set(deal.hero + deal.flop)
        let unseen = Deck.all.filter { !visible.contains($0) }
        let possible = unseen.indices.dropLast().lazy.flatMap { first in
            unseen[(first + 1)...].lazy.map { [unseen[first], $0] }
        }
        // Choose a real pair and a high-card hand. Neither is presented as the
        // actual opponent holding. The exercise filters a declared call range.
        guard let made = possible.first(where: { bestHandOfAny($0 + deal.flop).category == 1 }),
              let high = possible.first(where: { bestHandOfAny($0 + deal.flop).category == 0 }) else {
            preconditionFailure("This flop requires both a pair and a high-card candidate")
        }
        let blocked = [deal.flop[0], made[1]]
        let candidates = [made, high, blocked].map { same(MasteryCourseContent.cardNames($0)) }
        let options = arranged(candidates, rotate: deal.open % 3)
        return MasteryCourseContent.scenario(id, Copy("플랍에서 콜할 수 있는 패", "Hands that call the flop"),
            Copy("별도의 플랍 상황을 가정해요. 상대는 원 페어 이상일 때만 콜하는 규칙을 쓰고 방금 콜했어요. 이 보드에서 규칙과 보이는 카드에 모두 맞는 후보는?",
                 "Take a separate flop. The opponent calls only with a pair or better, and just called. Which combo fits the rule and the visible cards?"),
            options.values, answer: options.firstIndex,
            Copy("가능한 후보 두 개를 공용 카드와 합쳐 보면 하나는 원 페어, 하나는 하이 카드예요. 공용 카드와 겹친 후보는 처음부터 나올 수 없어요.",
                 "Add the flop to each possible combo: one makes a pair, the other only high card. The one with a board card can't happen."),
            evidence: deal.evidence(3))
    }

    static func boardChange(_ id: String, _ deal: Deal, revised: Bool = false) -> TableCourseActivity {
        if revised, id == "R2-03" {
            return MasteryCourseContent.scenario(id, Copy("스트레이트를 완성하는 리버", "Rivers that make a straight"),
                Copy("리버에 어떤 카드가 나오면 내 8과 7로 스트레이트가 될까요?",
                     "Which river ranks complete a straight with your 8 and 7?"),
                [Copy("5와 10", "5 and 10"), same("5"), same("10"), Copy("4와 9", "4 and 9")], answer: 0,
                Copy("6, 7, 8, 9가 이어져 있어요. 5나 10이 나오면 다섯 장이 이어져요.",
                     "You have 6, 7, 8, 9. Either a 5 or a 10 completes five in a row."), evidence: deal.evidence(4))
        }
        if revised, id == "S3-03" {
            return MasteryCourseContent.scenario(id, Copy("겹치는 아웃 세기", "Count overlapping outs"),
                Copy("상대에게는 스페이드도, 6이나 J도 없어요. 리버에서 내 스트레이트나 플러시를 완성하는 서로 다른 카드는 몇 장일까요?",
                     "Your opponent holds no spades, sixes or jacks. How many distinct river cards complete your straight or flush?"),
                ["15", "17", "9", "8"].map(same), answer: 0,
                Copy("스페이드 9장과 6 또는 J 8장 중 6♠와 J♠가 겹쳐요. 9 + 8 − 2 = 15장이에요.",
                     "Nine spades and eight sixes or jacks share 6♠ and J♠. 9 + 8 − 2 = 15 cards."),
                evidence: deal.evidence(4))
        }
        let turn = deal.turn[3]
        let pairs = deal.flop.contains { $0.rank == turn.rank }
        let flush = deal.turn.filter { $0.suit == turn.suit }.count >= 3
        let answer = (pairs ? 1 : 0) + (flush ? 2 : 0)
        return MasteryCourseContent.scenario(id, Copy("턴 카드로 바뀐 보드", "What the turn changes"),
            Copy("오른쪽 끝 카드가 턴이에요. 이 카드가 보드를 페어로 만들었는지, 이 무늬가 보드에 세 장 이상이 됐는지 확인해요.",
                 "The rightmost card is the turn. Check whether it pairs the flop and whether its suit now appears at least three times on board."),
            [Copy("둘 다 해당 없어요", "Neither condition holds"),
             Copy("보드 페어만 만들어요", "It only pairs the flop"),
             Copy("이 무늬만 보드에 세 장 이상이에요", "Only its suit reaches three or more"),
             Copy("두 가지 모두 해당해요", "Both conditions hold")], answer: answer,
            Copy("턴 카드와 같은 랭크가 플랍에 있는지 봐요. 턴 카드와 같은 무늬는 턴까지 \(deal.turn.filter { $0.suit == turn.suit }.count)장이에요. 이에 따라 가능한 패가 달라져요.",
                 "See if the turn's rank is on the flop. Board cards in the turn's suit: \(deal.turn.filter { $0.suit == turn.suit }.count), turn included. That changes which hands are possible."),
            evidence: deal.evidence(4))
    }

    static func price(_ id: String, _ deal: Deal, revised: Bool = false) -> TableCourseActivity {
        if revised, id == "S10-04" {
            return MasteryCourseContent.scenario(id, Copy("최종 팟으로 콜 가격 구하기", "Price a call by the final pot"),
                Copy("턴 팟은 29예요. 상대가 10을 올인했고 콜할 칩은 충분해요. 본전에 필요한 몫을 구하는 식은?",
                     "The turn pot is 29. They shove 10 and you can call. How do you find the break-even share?"),
                ["10 ÷ (29 + 10 + 10)", "10 ÷ (29 + 10)", "10 ÷ (29 + 29 + 10 + 10)"].map(same), answer: 0,
                Copy("턴 시작 팟에 올인과 내 콜을 한 번씩 더해요. 최종 팟 49에서 내 콜은 10이에요.",
                     "Count the starting pot, shove and call once each. Your call costs 10 of the final 49."), evidence: deal.evidence(4))
        }
        let options = arranged([same("\(deal.shove) ÷ \(deal.finalPot)"),
                                same("\(deal.shove) ÷ \(deal.turnPot + deal.shove)"),
                                same("\(deal.shove) ÷ \(deal.turnPot)")], rotate: deal.open % 3)
        let context = deal.streets
        return MasteryCourseContent.scenario(id, Copy("턴 콜의 본전 기준", "Break-even on the turn"),
            Copy("\(context.text(in: .korean)) \(deal.turnOpening.text(in: .korean)) 내 스택은 콜할 만큼 있고 앤티와 수수료는 없어요. 콜이 본전이려면 팟의 얼마가 필요할까요?",
                 "\(context.text(in: .english)) \(deal.turnOpening.text(in: .english)) You can call. No antes or fees. What share of the pot breaks even?"),
            options.values, answer: options.firstIndex,
            Copy("턴 시작 팟에 상대의 올인과 내 콜을 모두 더해요. 내가 더 내는 칩을 그 최종 팟으로 나눠요.",
                 "Add the all-in and your call to the turn pot. Divide what you pay by that final pot."),
            evidence: deal.evidence(4), reveal: deal.potHistory + [
                Row(Copy("콜한 뒤 팟", "Pot after a call"), same("\(deal.turnPot) + \(deal.shove) + \(deal.shove) = \(deal.finalPot)")),
            ])
    }

    static func decision(_ id: String, _ deal: Deal, revised: Bool = false) -> TableCourseActivity {
        let visible = Set(deal.hero + deal.opponent + deal.turn)
        let rivers = Deck.all.filter { !visible.contains($0) }
        let outcomes = rivers.map { compareHands(hero: deal.hero + deal.turn + [$0], villain: deal.opponent + deal.turn + [$0]) }
        let wins = outcomes.count { $0 == 0 }, ties = outcomes.count { $0 == 2 }
        if revised, id == "S5-05" {
            return MasteryCourseContent.scenario(id, Copy("무승부를 포함한 콜 계산", "Price a call with ties"),
                Copy("리버 \(rivers.count)장 중 승리는 \(wins)장, 무승부는 \(ties)장이에요. 팟 23에 상대가 8을 올인했어요. 무승부 몫까지 계산하면 어떤 판단이 맞을까요?",
                     "Of \(rivers.count) rivers, you win on \(wins) and tie on \(ties). Your opponent shoves 8 into 23. Which math and decision are right?"),
                [Copy("콜 · (\(wins) + \(ties)) ÷ 44 > 8 ÷ 39", "Call · (\(wins) + \(ties)) ÷ 44 > 8 ÷ 39"),
                 Copy("폴드 · (\(wins) + \(ties) ÷ 2) ÷ 44 < 8 ÷ 39", "Fold · (\(wins) + \(ties) ÷ 2) ÷ 44 < 8 ÷ 39"),
                 Copy("폴드 · \(wins) ÷ 44 < 8 ÷ 39", "Fold · \(wins) ÷ 44 < 8 ÷ 39")], answer: 1,
                Copy("무승부면 둘이 팟을 나눠요. 무승부 한 장을 승리 절반으로 세면 평균 몫은 본전 기준보다 작아서 폴드해요.",
                     "Each tie pays half a pot. Counting each tie as half a win puts your share below break-even, so fold."),
                evidence: deal.evidence(4, showOpponent: true))
        }
        let comparison = (2 * wins + ties) * deal.finalPot - 2 * deal.shove * rivers.count
        let best = comparison > 0 ? 0 : comparison < 0 ? 1 : 2
        return MasteryCourseContent.scenario(id, Copy("가능한 리버를 모두 고려한 결정", "Decide across every river"),
            Copy("턴에 둘만 남았고 팟은 \(KO.copula(deal.turnPot)) \(deal.turnOpening.text(in: .korean)) 콜할 칩은 충분해요. 상대 패는 연습용 가정이에요. 콜하면 리버를 열고 추가 베팅 없이 쇼다운해요. 수수료가 없다면 어느 쪽의 EV가 더 높을까요?",
                 "Two players are left and the pot is \(deal.turnPot). \(deal.turnOpening.text(in: .english)) You can call. Assume the hand shown. A call deals the river, with no more bets or fees. Which choice has the higher EV?"),
            [Copy("콜", "Call"), Copy("폴드", "Fold"), Copy("둘 다 같아요", "Same EV")], answer: best,
            Copy("이기는 리버는 팟 전부, 비기는 리버는 절반을 받아요. 가능한 리버의 평균 팟 몫과 콜의 본전 기준을 비교해요.",
                 "A win pays the whole pot and a tie pays half. Compare your average share across the rivers with the break-even price."),
            evidence: deal.evidence(4, showOpponent: true), reveal: [
                Row(Copy("이기는 리버 · 비기는 리버", "Winning rivers · tying rivers"), same("\(wins) · \(ties)")),
                Row(Copy("평균 팟 몫", "Expected share"), same("(\(wins) + \(ties) ÷ 2) ÷ \(rivers.count)")),
                Row(Copy("본전에 필요한 팟 몫", "Break-even share"), same("\(deal.shove) ÷ \(deal.finalPot)")),
            ])
    }

    static func showdown(_ id: String, _ deal: Deal) -> TableCourseActivity {
        let a = bestFiveCards(deal.hero + deal.board), b = bestFiveCards(deal.opponent + deal.board)
        return MasteryCourseContent.scenario(id, Copy("이 리버의 쇼다운", "Showdown on this river"),
            Copy("둘이 쇼다운까지 갔다고 가정한 리버예요. 각자 가장 강한 다섯 장을 비교해요. 이 리버에서는 누가 팟을 가져갈까요?",
                 "Suppose both players went to showdown on this river. Compare each player's strongest five. Who gets the pot this time?"),
            [Copy("내가 이겨요", "You win"), Copy("상대가 이겨요", "Opponent wins"), Copy("팟을 나눠요", "Split the pot")],
            answer: compareHands(hero: a, villain: b),
            Copy("가장 강한 다섯 장이 승부를 정해요. 이 결과는 턴에서 콜이나 폴드의 평균 손익을 바꾸지 않아요.",
                 "The strongest five win this pot. The river doesn't change what the call was worth."),
            evidence: deal.evidence(5, showOpponent: true), reveal: [
                Row(Copy("내 베스트 5", "Your best five"), same(MasteryCourseContent.cardNames(a))),
                Row(Copy("상대 베스트 5", "Opponent's best five"), same(MasteryCourseContent.cardNames(b))),
            ])
    }

    private static func arranged(_ options: [Copy], rotate: Int) -> (values: [Copy], firstIndex: Int) {
        let values = Array(options[rotate...]) + Array(options[..<rotate])
        return (values, (options.count - rotate) % options.count)
    }
}
