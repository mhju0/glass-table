// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import SwiftUI
import GlassTableDrills

/// `sheet(item:)` currency for the replay sheets in 기록.
extension Concept: @retroactive Identifiable {
    public var id: String { rawValue }
}

/// Korean title for a concept, taken from the node that teaches it so the path and
/// every other surface can never drift apart.
func conceptTitle(_ c: Concept) -> String {
    Curriculum.allNodes.first { Curriculum.taughtConcept(of: $0) == c }?.title
        ?? c.rawValue
}

/// One line under the skill's name, in both languages, beside the Practice button too.
func conceptBlurb(_ c: Concept, language: LearningLanguage = .korean) -> String {
    switch c {
    case .showdown:    return language.text("누가 이겼는지 읽어요", "Read who won the hand")
    case .potMath:     return language.text("팟이 얼마인지 세어 봐요", "Count the chips in the pot")
    case .position:    return language.text("내 뒤에 몇 명이 남았는지 봐요", "See how many act after you")
    case .combos:      return language.text("가능한 콤보를 세어 봐요", "Count what they can hold")
    case .potOdds:     return language.text("콜에 필요한 몫을 구해요", "Find the share a call needs")
    case .outs:        return language.text("이기는 카드를 세어 봐요", "Count the cards that win")
    case .equitySense: return language.text("팟에서 내 몫을 어림해 봐요", "Estimate your pot share")
    case .evCall:      return language.text("이길 때와 질 때를 함께 따져요", "Weigh wins against losses")
    case .callFold:    return language.text("이길 확률과 가격을 비교해요", "Compare chance and price")
    case .rangeNotation: return language.text("표기마다 몇 콤보인지 세어 봐요", "Count each label's combos")
    case .rfi:           return language.text("오픈할 패인지 판단해요", "Decide whether to open")
    case .rangeRead:     return language.text("상대의 패를 좁혀 가요", "Narrow down their hands")
    case .hitFrequency:  return language.text("몇 %가 보드와 맞는지 봐요", "See what % of hands connect")
    case .rangeAdvantage: return language.text("두 레인지의 몫을 비교해요", "Compare the two ranges")
    case .evLoss:      return language.text("그 선택으로 놓친 이득을 봐요", "See what a choice gave up")
    case .actionRead:  return language.text("어떤 패가 벳하는지 봐요", "See which hands would bet")
    case .defend:      return language.text("폴드, 콜, 3벳을 골라요", "Choose fold, call or 3-bet")
    case .mdf:         return language.text("폴드해도 되는 한도를 구해요", "Find how much you can fold")
    }
}
