import GlassTableDrills
import GlassTableEngine

enum GradedTableLearning {
    static func takeaway(_ turn: TableView.TurnRecord, hand: TableHand?, language: LearningLanguage) -> String {
        switch turn.verdict {
        case let .chart(verdict):
            // The opener's rule and this hand's place in it, as the defend lesson shows.
            if let hand, let handClass = HandClass(hand.hero) {
                return DefendChart.reason(for: handClass, vsOpenFrom: hand.villainSeat, language: language)
            }
            switch verdict.chart {
            case .fold:
                return language.text("이 시작 패는 차트에서 내려놓는 쪽에 속해요.",
                                     "The chart folds this starting hand.")
            case .call:
                return language.text("이 시작 패는 차트에서 따라가는 쪽에 속해요. 다시 올리는 패와는 구분해요.",
                                     "The chart calls with this starting hand and doesn't raise again.")
            case .threeBet:
                return language.text("이 시작 패는 차트에서 다시 올리는 쪽에 속해요. 공용 카드가 나오기 전의 기준이에요.",
                                     "The chart raises again with this hand. It covers play before the shared cards.")
            }
        case .ev:
            // The verdict above names the best choice, so this line only says what its numbers leave out.
            return language.text("이후 베팅이 없다고 보고 계산했어요. 실제 플레이에서는 이후 행동도 중요해요.",
                                 "The averages assume no more bets. In real play, later actions matter too.")
        }
    }

    static func basis(_ turn: TableView.TurnRecord, language: LearningLanguage) -> String {
        switch turn.verdict {
        case .chart:
            return language.text("앱의 공개된 디펜드 차트와 비교했어요. 칩 손실을 계산한 점수는 아니에요. 1bb는 빅 블라인드만큼의 칩이에요.",
                                 "Compared with the app's defend chart, not scored by chips lost. 1bb is one big blind's worth of chips.")
        case .ev:
            return language.text("현재 상대 레인지와 공개된 규칙으로 계산해요. 이후 베팅과 레이크는 제외해요. 값은 지금부터 받을 칩에서 더 넣을 칩을 뺀 평균이에요. 이미 팟에 넣은 칩은 세지 않아서 폴드는 0bb예요. 1bb는 빅 블라인드만큼의 칩이에요.",
                                 "Uses their range and published rules. No later bets or rake. Each value is average chips won minus chips added. Chips already in don't count, so a fold is 0bb. 1bb is one big blind's worth of chips.")
        }
    }
}
