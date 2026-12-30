import Foundation
import GlassTableEngine

public enum LearningLanguage: String, Codable, CaseIterable, Sendable {
    case korean = "ko"
    case english = "en"

    public func text(_ korean: String, _ english: String) -> String {
        self == .korean ? korean : english
    }

    public static func preferred(in identifiers: [String]) -> Self {
        for identifier in identifiers {
            let code = identifier.lowercased().split(separator: "-").first
            if code == "ko" { return .korean }
            if code == "en" { return .english }
        }
        return .english
    }
}

public extension Concept {
    /// The real poker term for a lesson, shown as a small tag under its everyday title
    /// so the learner picks up the word players actually use.
    func term(in language: LearningLanguage) -> String {
        switch self {
        case .showdown: language.text("쇼다운", "Showdown")
        case .potMath: language.text("팟 계산", "Pot size")
        case .position: language.text("포지션", "Position")
        case .combos: language.text("콤보", "Combos")
        case .potOdds: language.text("팟 오즈", "Pot odds")
        case .outs: language.text("아웃", "Outs")
        case .equitySense: language.text("에퀴티", "Equity")
        case .evCall: language.text("EV 계산", "Expected value")
        case .callFold: language.text("콜/폴드", "Call or fold")
        case .rangeNotation: language.text("레인지 표기법", "Range notation")
        case .rfi: language.text("오픈 차트 (RFI)", "Opening ranges (RFI)")
        case .rangeRead: language.text("레인지 읽기", "Range reading")
        case .hitFrequency: language.text("레인지 적중 빈도", "Range hit frequency")
        case .rangeAdvantage: language.text("레인지 어드밴티지", "Range advantage")
        case .evLoss: language.text("EV 손실", "EV loss")
        case .actionRead: language.text("행동 읽기", "Action reading")
        case .defend: language.text("디펜드 차트", "Defending against a raise")
        case .mdf: language.text("최소 방어 빈도", "Minimum defense frequency")
        }
    }
}

public extension LearningTrack.ID {
    func title(in language: LearningLanguage) -> String {
        switch self {
        case .basics: language.text("기본기", "The basics")
        case .startingHands: language.text("시작 패", "Starting hands")
        case .priceAndChance: language.text("가격과 확률", "Price and chance")
        case .readingOpponents: language.text("상대 읽기", "Reading opponents")
        case .deeper: language.text("더 깊이 (선택)", "Go deeper (optional)")
        }
    }
}

public extension Position {
    /// The name the table ring gives the seat, with the poker term beside it. One seat
    /// has one name everywhere, so the learner can find it on the ring.
    func plainName(in language: LearningLanguage) -> String {
        "\(seatName(in: language).replacingOccurrences(of: "\n", with: " ")) (\(rawValue))"
    }

    /// The same name where it stands inside a sentence, e.g. "the fourth seat (HJ)". Korean closes
    /// the space before the term, because a particle follows it: "네 번째 자리(HJ)부터".
    func nameInSentence(in language: LearningLanguage) -> String {
        switch self {
        case .co: language.text("딜러 앞 자리(CO)", "the seat before the dealer (CO)")
        case .btn: language.text("딜러 자리(BTN)", "the dealer (BTN)")
        default:
            language.text(plainName(in: .korean).replacingOccurrences(of: " (", with: "("),
                          "the " + plainName(in: .english).prefix(1).lowercased() + plainName(in: .english).dropFirst())
        }
    }
}

public extension HandClass {
    /// The class in everyday words, with ranks as printed on card faces (10, not T),
    /// so "T8o" reads as the two cards the learner is actually holding.
    func plainName(in language: LearningLanguage) -> String {
        let hi = Self.faceRank(high), lo = Self.faceRank(low)
        if isPair { return language.text("\(hi) 두 장", "\(hi)-\(hi) pair") }
        return suited
            ? language.text("\(KO.and(hi)) \(lo) · 같은 무늬", "\(hi) and \(lo), same suit")
            : language.text("\(KO.and(hi)) \(lo) · 서로 다른 무늬", "\(hi) and \(lo), different suits")
    }

    private static func faceRank(_ rank: Int) -> String {
        rank == 10 ? "10" : rankChars[rank - 2]
    }
}

public extension Archetype {
    /// The style as poker players name it. English prints these as names, never as the stored value.
    func name(in language: LearningLanguage) -> String {
        switch self {
        case .nit, .tag, .lag: name
        case .station: language.text(name, "Calling Station")
        case .maniac: language.text(name, "Maniac")
        case .casual: language.text(name, "Casual")
        }
    }

    func beginnerTitle(in language: LearningLanguage) -> String {
        switch self {
        case .nit: language.text("신중형", "Cautious")
        case .tag: language.text("선별형", "Selective")
        case .lag: language.text("공격형", "Aggressive")
        case .station: language.text("콜 위주형", "Caller")
        case .maniac: language.text("매우 공격형", "Very aggressive")
        case .casual: language.text("캐주얼형", "Casual")
        }
    }

    func beginnerDescription(in language: LearningLanguage) -> String {
        switch self {
        case .nit: language.text("좋은 카드일 때만 참여해요", "Joins only with strong cards")
        case .tag: language.text("카드를 골라서 참여하고, 참여하면 자주 올려요", "Picks hands carefully, then often raises")
        case .lag: language.text("많은 카드로 참여하고 자주 올려요", "Plays many hands and often raises")
        case .station: language.text("자주 참여하지만 잘 안 올려요", "Joins often but rarely raises")
        case .maniac: language.text("아주 자주 참여하고 금액도 자주 올려요", "Joins very often and frequently raises")
        case .casual: language.text("자주 참여하고, 가끔 블러프해요", "Joins often and sometimes bluffs")
        }
    }
}

public struct ConceptIntroduction: Sendable {
    public let title: String
    public let why: String
    public let how: String

    public static func make(_ concept: Concept, language: LearningLanguage) -> Self {
        let copy: (String, String, String, String, String, String)
        switch concept {
        case .showdown:
            copy = ("누가 이길까요?", "Who wins?", "두 패를 비교하면 승자가 보여요.", "Compare two hands to find the winner.", "각자의 카드와 공용 카드를 합쳐 가장 좋은 다섯 장을 찾고 서로 비교해요.", "Find the best five cards using each player's cards and the shared cards.")
        case .potMath:
            copy = ("팟에 든 칩 세기", "Count the pot", "팟을 알면 콜이 싼지 비싼지 보여요.", "The pot shows whether a call is cheap.", "각 행동으로 새로 들어온 칩을 더해요. 포기한 사람이 낸 칩도 남아요.", "Add the chips each action puts in. Chips from players who fold stay in the pot.")
        case .position:
            copy = ("누가 먼저 행동할까요?", "Who acts first?", "나중에 행동하면 앞사람의 선택이 보여요.", "Act later and you see what others do.", "딜러 버튼을 찾고, 공용 카드가 나오기 전과 나온 뒤의 순서를 비교해요.", "Find the dealer button. Compare the order before and after shared cards appear.")
        case .combos:
            copy = ("가능한 두 장 조합", "Two-card combos", "콤보는 상대가 들 수 있는 두 장 조합 하나예요.", "A combo is one exact two-card hand.", "AK 같은 표기를 무늬까지 정한 콤보로 펼치고, 보이는 카드를 쓰는 콤보는 빼고 세요.", "Split a label like AK into exact combos, drop any with a visible card, then count.")
        case .potOdds:
            copy = ("언제 콜할 만할까요?", "When is a call worth it?", "이길 가능성과 내야 할 가격을 함께 봐야 해요.", "Your win chance must justify the price.", "지금 낼 금액을 콜한 뒤의 전체 팟으로 나눠요.", "Divide your call by the pot after calling.")
        case .outs:
            copy = ("어떤 리버 카드가 이길까요?", "Which river cards win?", "패가 좋아져도 지는 카드가 있어요.", "Some cards help, but you still lose.", "마지막 공용 카드로 나오면 내 패가 상대 패를 이기게 되는 카드만 세요.", "Count only the cards that would make you win as the last shared card.")
        case .equitySense:
            copy = ("끝까지 가면 이길 가능성", "Your chance to win", "카드가 더 나와도 유리한지 가늠해 봐요.", "Estimate how often your cards hold up.", "끝까지 갔을 때 내가 이길 가능성을 예상해요. 무승부는 몫을 나눠요.", "Estimate how often you win by the end. Ties count as your share of the pot.")
        case .evCall:
            copy = ("이 콜의 평균 손익", "What is this call worth?", "한 번의 결과보다 여러 번의 평균을 봐요.", "Look at the average, not at one result.", "이길 때 얻는 금액과 질 때 잃는 금액을 각각 일어날 확률로 따져 봐요.", "Weigh what you win and lose by the chance of each outcome.")
        case .callFold:
            copy = ("이 가격에 콜할까요?", "Call at this price?", "좋은 카드라도 가격이 너무 높을 수 있어요.", "Even a good hand can cost too much.", "이길 가능성을 콜 가격과 비교해요.", "Compare your win chance with the price.")
        case .rangeNotation:
            copy = ("짧은 패 표기 읽기", "Read hand shorthand", "짧은 표기 하나가 여러 시작 카드를 뜻해요.", "One short label can mean many hands.", "페어, 같은 무늬, 다른 무늬로 나눠서 모양마다 콤보가 몇 개인지 세요.", "Split hands into pairs, same suit and different suits, then count each group.")
        case .rfi:
            copy = ("먼저 레이즈할까요?", "Should you raise first?", "뒤에 남은 사람이 많으면 더 신중히 골라요.", "With more players behind you, be pickier.", "연습 차트에서 내 자리와 카드를 찾아요.", "Find your seat and cards on the chart.")
        case .rangeRead:
            copy = ("상대는 어떤 패일까요?", "What could they hold?", "상대 패를 하나로만 단정하지 않아요.", "Don't put them on just one hand.", "상대의 행동과 습관을 보고, 맞는 패의 범위가 얼마나 넓은지 골라요.", "Pick how wide a range of hands fits the opponent's actions and habits.")
        case .hitFrequency:
            copy = ("공용 카드와 잘 맞을까요?", "Does the board help?", "같은 보드라도 어떤 시작 카드에는 잘 맞고, 어떤 시작 카드에는 빗나가요.", "The same board can fit one starting hand and miss another.", "가능한 패 중 페어 이상이 몇 %인지 예상해요.", "Estimate how many have a pair or better.")
        case .rangeAdvantage:
            copy = ("어느 쪽이 더 유리할까요?", "Which side is favored?", "강한 패를 더 자주 가진 쪽을 살펴봐요.", "See who holds strong hands more often.", "두 레인지가 팟을 얼마씩 가져갈지 비교해요.", "Compare each range's share of the pot.")
        case .evLoss:
            copy = ("더 나은 선택과의 차이", "Gap to a better choice", "한 번 이기거나 졌다고 선택을 평가하지 않아요.", "One win or loss says little about a choice.", "콜과 폴드의 평균값을 비교해 나은 쪽을 골라요.", "Compare the averages of a call and a fold.")
        case .actionRead:
            copy = ("행동 뒤에 남는 패", "Hands behind an action", "상대의 행동 규칙으로 가능한 패를 좁혀요.", "Use their rules to narrow their hands.", "행동 뒤에 남은 콤보 중에서 페어 이상이 된 콤보가 몇 %인지 예상해요.", "Estimate how many of the combos left after the action have a pair or better.")
        case .defend:
            copy = ("상대가 먼저 올렸어요", "An opponent raised", "상대가 얼마나 자주 참여하는지에 맞춰요.", "Adjust to how often they play.", "차트에서 내 카드를 찾아 폴드, 콜, 다시 올리기 중 하나를 골라요.", "Find your hand on the chart, then choose fold, call, or raise again.")
        case .mdf:
            copy = ("얼마나 자주 계속할까요?", "How often to continue?", "내가 너무 자주 포기하면 상대는 약한 패로 벳해도 이득을 볼 수 있어요.", "Folding too often can make an opponent's bluffs profitable.", "팟과 베팅 크기로 전체 방어 비율을 구해요. 특정 카드의 정답은 아니에요.", "The pot and bet give your overall defense rate, not the answer for one hand.")
        }
        return Self(title: language.text(copy.0, copy.1), why: language.text(copy.2, copy.3), how: language.text(copy.4, copy.5))
    }
}
