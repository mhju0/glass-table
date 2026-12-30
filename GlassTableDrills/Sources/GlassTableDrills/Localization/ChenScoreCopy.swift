// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import GlassTableEngine

/// The rule card that explains the starting-hand score behind the open chart.
public enum ChenScoreCopy {
    public static func title(in language: LearningLanguage) -> String {
        language.text("점수 계산법", "How the score works")
    }

    public static func intro(in language: LearningLanguage) -> String {
        language.text("차트는 빌 첸(Bill Chen)의 규칙을 바탕으로 시작 패 169가지에 점수를 매겨요. 높을수록 좋아요.",
                      "The chart scores the 169 starting hands, based on Bill Chen's rule. Higher is better.")
    }

    /// A rank and its points stay on one line (no-break spaces).
    public static func rules(in language: LearningLanguage) -> [String] {
        language == .english ? [
            "Start from your higher card: A is 10, K\u{00A0}8, Q\u{00A0}7, J\u{00A0}6; 10 to 2 count half (9 = 4.5)",
            "Pair: double it, at least 5. Skip the rest.",
            "Same suit: +2",
            "Gap between ranks: 1 card −1, 2 cards −2, 3 cards −4, 4 or more −5",
            "Both below Q, gap of 1 card or less: +1",
        ] : [
            "높은 카드 한 장으로 시작: A는 10, K는\u{00A0}8, Q는\u{00A0}7, J는\u{00A0}6, 10~2는 숫자의 절반 (9 = 4.5)",
            "페어: 두 배, 최소 5. 나머지는 건너뛰어요.",
            "같은 무늬: +2",
            "두 숫자 사이의 빈 숫자: 1개는 −1, 2개는 −2, 3개는 −4, 4개 이상은 −5",
            "둘 다 Q보다 낮고 빈 숫자 1개 이하: +1",
        ]
    }

    /// "Your hand A♠K♠:" and the sum on the next line, worked out for the cards actually dealt.
    public static func handLine(_ cards: [Card], in language: LearningLanguage) -> String {
        guard let hand = HandClass(cards) else { return "" }
        // Higher card first, the same order as the line's starting card.
        let shown = cards.sorted { $0.rank > $1.rank }.map(\.display).joined()
        return language.text("내 패 \(shown):\n", "Your hand \(shown):\n") + DrillTerms.chen(hand, in: language)
    }

    public static func closing(in language: LearningLanguage) -> String {
        language.text("패를 줄 세우는 점수예요. 이길 확률이 아니에요.", "The score ranks hands. It is not a win chance.")
    }
}
