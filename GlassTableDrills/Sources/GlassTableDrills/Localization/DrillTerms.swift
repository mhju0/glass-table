// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import GlassTableEngine

/// Names are chosen from model values. Never translate a composed Korean sentence.
public enum DrillTerms {
    /// A number with its unit. English drops the plural for exactly one: "1 chip", "2 chips".
    public static func count(_ value: Int, _ unit: String) -> String {
        value == 1 && unit.hasSuffix("s") ? "1\(unit.dropLast())" : "\(value)\(unit)"
    }

    /// "1 player still acts", "3 players still act".
    static func stillAct(_ players: Int) -> String {
        count(players, " players") + (players == 1 ? " still acts" : " still act")
    }

    public static func actor(_ actor: PotMathSpot.Actor, in language: LearningLanguage) -> String {
        guard language == .english else { return actor.rawValue }
        switch actor {
        case .sb: return "SB"
        case .bb: return "BB"
        case .opener: return "Player A"
        case .caller1: return "Player B"
        case .caller2: return "Player C"
        }
    }

    /// The hand's name as a label or a choice: "Pair of Ks", "Two pair, K high".
    public static func hand(_ hand: HandBrief, in language: LearningLanguage) -> String {
        guard language == .english else { return handName(hand) }
        return englishHand(hand, label: true)
    }

    /// The hand's name inside an English sentence, lowercase as poker writing has it:
    /// "pair of Ks", "two pair, K high". Korean is the same as `hand`.
    public static func handInSentence(_ hand: HandBrief, in language: LearningLanguage) -> String {
        guard language == .english else { return handName(hand) }
        return englishHand(hand, label: false)
    }

    /// The sentence form with the article English puts before a lone name, as after
    /// "have" or "beats": "a pair of Ks", "an A-high flush", "a full house, Ks". High
    /// card, two pair, three and four of a kind take none. `capitalized` starts a
    /// sentence ("An A-high flush beats ..."). Korean is the same as `hand`.
    public static func handWithArticle(_ hand: HandBrief, in language: LearningLanguage,
                                       capitalized: Bool = false) -> String {
        guard language == .english else { return handName(hand) }
        let name = englishHand(hand, label: false)
        let phrase: String
        switch hand.category {
        case 1, 4, 5, 6, 8: phrase = (name.hasPrefix("A") || name.hasPrefix("8") ? "an " : "a ") + name
        default: phrase = name
        }
        return capitalized ? phrase.prefix(1).uppercased() + phrase.dropFirst() : phrase
    }

    /// The kind of hand without its rank, inside a sentence: "two pair", "royal flush".
    static func handKind(_ hand: HandBrief, in language: LearningLanguage) -> String {
        if hand.category == 8, hand.topRank == 14 { return language.text("로열 플러시", "royal flush") }
        let korean = ["하이 카드", "원 페어", "투 페어", "트리플", "스트레이트", "플러시", "풀하우스", "포카드", "스트레이트 플러시"]
        let english = ["high card", "pair", "two pair", "three of a kind", "straight", "flush",
                       "full house", "four of a kind", "straight flush"]
        return language.text(korean[hand.category], english[hand.category])
    }

    /// The kind of hand after "has": "one pair", "a straight". Korean needs no article.
    static func handKindHeld(_ hand: HandBrief) -> String {
        switch hand.category {
        case 0: return "only a high card"
        case 1: return "one pair"
        case 2, 3, 7: return handKind(hand, in: .english)
        default: return "a " + handKind(hand, in: .english)
        }
    }

    /// Closes the aside in "two pair, K high" or "full house, Ks" when the sentence goes
    /// on past the name: "Your two pair, K high, beats ...". Other names are unchanged.
    public static func closingAside(_ englishName: String) -> String {
        englishName.contains(", ") ? englishName + "," : englishName
    }

    private static func englishHand(_ hand: HandBrief, label: Bool) -> String {
        let rank = Card.displayRanks[hand.topRank - 2]
        func word(_ lowercase: String) -> String { label ? lowercase.prefix(1).uppercased() + lowercase.dropFirst() : lowercase }
        switch hand.category {
        case 0: return "\(rank) high"
        case 1: return word("pair") + " of \(rank)s"
        case 2: return word("two") + " pair, \(rank) high"
        case 3: return word("three") + " \(rank)s"
        case 4: return "\(rank)-high straight"
        case 5: return "\(rank)-high flush"
        case 6: return word("full") + " house, \(rank)s"
        case 7: return word("four") + " \(rank)s"
        default: return hand.topRank == 14 ? word("royal") + " flush" : "\(rank)-high straight flush"
        }
    }

    public static func action(_ action: DefendAction, in language: LearningLanguage) -> String {
        guard language == .english else { return action.rawValue }
        switch action {
        case .fold: return "Fold"
        case .call: return "Call"
        case .threeBet: return "Raise again"
        }
    }

    /// The same action as its answer button names it, where "Raise again" stands under the term.
    public static func answer(_ action: DefendAction, in language: LearningLanguage) -> String {
        action == .threeBet && language == .english ? "3-bet" : self.action(action, in: language)
    }

    /// The made-hand group as a label: "Top pair", "Two pair or better".
    public static func madeHand(_ hand: MadeHand, in language: LearningLanguage) -> String {
        guard language == .english else { return hand.korean }
        return capitalizedFirst(madeHandInSentence(hand, in: language))
    }

    /// The made-hand group inside an English sentence: "top pair". Korean is unchanged.
    public static func madeHandInSentence(_ hand: MadeHand, in language: LearningLanguage) -> String {
        guard language == .english else { return hand.korean }
        switch hand {
        case .air: return "no pair"
        case .weakPair: return "weak pair"
        case .topPair: return "top pair"
        case .strong: return "two pair or better"
        case .draw: return "draw"
        }
    }

    /// The range shape as a label: "Same-suit hands".
    public static func tendency(_ tendency: RangeTendency, in language: LearningLanguage) -> String {
        guard language == .english else { return tendencyWord(tendency) }
        return capitalizedFirst(tendencyInSentence(tendency, in: language))
    }

    /// The range shape inside an English sentence: "same-suit hands". Korean is unchanged.
    public static func tendencyInSentence(_ tendency: RangeTendency, in language: LearningLanguage) -> String {
        guard language == .english else { return tendencyWord(tendency) }
        switch tendency {
        case .pairs: return "pairs"
        case .suited: return "same-suit hands"
        case .offsuitBroadway: return "offsuit high cards"
        case .connectors: return "neighboring ranks"
        }
    }

    private static func capitalizedFirst(_ text: String) -> String { text.prefix(1).uppercased() + text.dropFirst() }

    public static func suit(_ suit: Int, in language: LearningLanguage) -> String {
        guard language == .english else { return suitKoreanName(suit) }
        return ["clubs", "diamonds", "hearts", "spades"][suit]
    }

    /// The board in headline size: the high card on a line of its own, so the text
    /// breaks at the same place in both languages.
    static func boardHeadline(_ texture: BoardTexture, in language: LearningLanguage) -> String {
        var text = board(texture, in: language)
        if let gap = text.range(of: " · ") { text.replaceSubrange(gap, with: "\n") }
        return text
    }

    public static func board(_ texture: BoardTexture, in language: LearningLanguage) -> String {
        guard language == .english else { return texture.summary }
        let suitShape: String
        if texture.topSuitCount == texture.cardCount { suitShape = "one suit" }
        else if texture.topSuitCount >= 3 { suitShape = "flush possible" }
        else if texture.topSuitCount == 2 { suitShape = "two suits" }
        else { suitShape = "three suits" }
        var parts = ["\(Card.displayRanks[texture.highCard - 2]) high", suitShape]
        if texture.isPaired { parts.append("paired") }
        if texture.straightiness >= 2 { parts.append("connected") }
        return parts.joined(separator: " · ")
    }

    /// The hand's score worked out with the rule card's own words, ending on the score.
    public static func chen(_ hand: HandClass, in language: LearningLanguage) -> String {
        let english = language == .english
        let high = hand.high
        let rank = Card.displayRanks[high - 2]
        let base: Double = high == 14 ? 10 : high == 13 ? 8 : high == 12 ? 7
            : high == 11 ? 6 : Double(high) / 2
        let score = signed(Chen.score(hand))
        if hand.isPair {
            let points = english ? (base == 1 ? " point" : " points") : "점"
            var line = "\(rank) \(decimalText(base))\(points) × 2 = \(decimalText(base * 2))"
            if base * 2 < 5 { line += english ? " → pair minimum 5" : " → 페어 최소 5" }
            return line + (base * 2 < 5 ? " = \(score)" : "")
        }
        let penalty = hand.gap == 0 ? 0 : hand.gap == 1 ? 1 : hand.gap == 2 ? 2
            : hand.gap == 3 ? 4 : 5
        var parts = ["\(rank) \(decimalText(base))"]
        if hand.suited { parts.append(english ? "same suit +2" : "같은 무늬 +2") }
        if hand.gap > 0 {
            parts.append(english ? "\(hand.gap)-card gap −\(penalty)" : "빈 숫자 \(hand.gap)개 −\(penalty)")
        }
        if hand.gap <= 1 && hand.high < 12 { parts.append(english ? "both below Q +1" : "둘 다 Q 아래 +1") }
        // Two terms a line, so the sum breaks at the same place in both languages.
        return stride(from: 0, to: parts.count, by: 2)
            .map { parts[$0..<min($0 + 2, parts.count)].joined(separator: " · ") }
            .joined(separator: "\n") + " = \(score)"
    }

    /// A score with a typographic minus, matching the rule card.
    private static func signed(_ x: Double) -> String {
        x < 0 ? "−" + decimalText(-x) : decimalText(x)
    }
}
