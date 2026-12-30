// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import Foundation
import GlassTableDrills

struct ReferenceText: Equatable {
    let korean: String
    let english: String

    init(_ korean: String, _ english: String) {
        self.korean = korean; self.english = english
    }

    func text(in language: LearningLanguage) -> String {
        language == .korean ? korean : english
    }
}

/// General definitions only. Looking up a term never receives the current spot or answer.
struct GlossaryEntry: Identifiable, Equatable {
    let id: String
    let name: ReferenceText
    let meaning: ReferenceText
    let aliases: [String]
}

enum GlossaryCatalog {
    private static func entry(_ id: String, _ korean: String, _ english: String,
                              _ koreanMeaning: String, _ englishMeaning: String,
                              aliases: [String] = []) -> GlossaryEntry {
        GlossaryEntry(id: id, name: ReferenceText(korean, english),
                      meaning: ReferenceText(koreanMeaning, englishMeaning), aliases: aliases)
    }

    static let entries: [GlossaryEntry] = [
        entry("chip", "칩", "Chip",
              "테이블에서 내고 가져오는 연습용 단위로, 현금 가치는 없어요. 자유 플레이와 팟 세기에서 스몰 블라인드는 1칩, 빅 블라인드는 2칩이에요.",
              "Practice units you bet and win. No cash value. In free play and pot counting, the small blind is 1 chip and the big blind is 2.", aliases: ["chips", "팟 세기", "pot math"]),
        entry("pot", "팟", "Pot",
              "가운데 모인 칩이에요. 폴드해도 이미 낸 칩은 팟에 남아요. 마지막에 이긴 사람이 가져가고, 가장 좋은 다섯 장이 똑같이 강하면 나눠 가져요.",
              "The chips in the middle. What you've paid stays there even if you fold. The winner takes it. Equally strong best fives split it."),
        entry("blinds", "블라인드", "Blinds",
              "카드를 받기 전에 두 자리가 먼저 내는 칩이에요. SB는 스몰 블라인드, BB는 빅 블라인드예요. 두 명이 할 때는 버튼이 SB를 내고, 프리플랍에서 먼저 행동해요.",
              "Chips that two seats put in before the deal. SB is the small blind, BB the big blind. With two players, the button is SB and acts first preflop.", aliases: ["blind", "SB", "small blind", "스몰 블라인드", "빅 블라인드", "작은 블라인드", "큰 블라인드"]),
        entry("big-blind", "bb · 빅 블라인드 단위", "bb · Big-blind unit",
              "1bb는 빅 블라인드만큼의 칩이에요. 스택과 팟을 블라인드 크기로 비교할 때 써요. 블라인드가 1/2칩이면 1bb는 2칩이에요.",
              "1bb is one big blind's worth of chips. Use it to compare stacks and pots by blind size. With 1/2-chip blinds, 1bb is 2 chips.", aliases: ["bb", "BB", "big blind", "big-blind"]),
        entry("dealer-button", "딜러 버튼", "Dealer button",
              "D 또는 BTN 표시예요. 핸드마다 한 자리씩 옮겨 가며 블라인드와 행동 순서의 기준이 돼요.",
              "The D or BTN marker. It moves each hand and sets the blinds and the action order.", aliases: ["D", "BTN", "button", "버튼"]),
        entry("position", "포지션", "Position",
              "딜러 버튼을 기준으로 한 자리예요. 앱의 8인 테이블에서 UTG는 첫 자리, UTG+1은 두 번째 자리, LJ(로우잭)는 세 번째 자리, HJ(하이잭)는 네 번째 자리예요. CO(컷오프)는 딜러 바로 앞 자리, BTN은 딜러, SB와 BB는 블라인드예요. 공용 카드가 나온 뒤에는 남은 사람 중 딜러 왼쪽부터 행동해요.",
              "Your seat relative to the dealer button. With eight players, UTG is the first seat, UTG+1 the second, LJ (lojack) the third and HJ (hijack) the fourth. CO (cutoff) sits before the dealer, BTN is the dealer, and SB and BB are the blinds. After the flop, play starts left of the dealer.", aliases: ["UTG", "UTG+1", "UTG1", "under-the-gun+1", "LJ", "lojack", "HJ", "CO", "cutoff", "hijack", "under the gun", "자리"]),
        entry("hand", "핸드 · 패", "Hand",
              "핸드는 카드를 받고 승부가 날 때까지의 한 판, 패는 내가 가진 카드예요. 홀덤은 내 카드 두 장과 공용 카드 다섯 장 중 가장 좋은 다섯 장을 비교해요. 내 카드를 꼭 쓰지 않아도 돼요.",
              "One deal, or the cards you hold. Hold'em compares the best five from your two cards and the five shared cards. You can use both of your cards, one or neither."),
        entry("board", "보드 · 공용 카드", "Board · Shared cards",
              "모두가 함께 쓰는 카드예요. 플랍에 세 장, 턴에 한 장, 리버에 한 장이 더 나와요.",
              "Cards everyone shares: three on the flop, then one each on the turn and the river.", aliases: ["공용 카드", "shared cards", "community cards"]),
        entry("suits", "네 가지 무늬", "The four suits",
              "♠는 스페이드, ♥는 하트, ♦는 다이아몬드, ♣는 클럽이에요. 같은 무늬가 다섯 장이면 플러시예요. 홀덤은 무늬에 높고 낮음이 없어서, 가장 좋은 다섯 장이 똑같이 강하면 무승부예요.",
              "♠ is spades, ♥ hearts, ♦ diamonds and ♣ clubs. Five cards of one suit make a flush. Hold'em doesn't rank suits, so equally strong best fives tie.", aliases: ["suit", "무늬", "스페이드", "하트", "다이아몬드", "다이아", "클럽", "spade", "spades", "heart", "hearts", "diamond", "diamonds", "club", "clubs"]),
        entry("showdown", "쇼다운", "Showdown",
              "마지막까지 남은 사람들이 패를 공개해 가장 좋은 다섯 장을 비교하는 순간이에요. 모두 폴드하고 한 명만 남으면 패를 공개하지 않고 핸드가 끝나요.",
              "The moment the remaining players show their cards and compare their best five. If everyone else folds, the hand ends without a showdown."),
        entry("hand-rank", "족보", "Hand ranking",
              "패의 종류를 강한 순서로 비교하는 기준이에요. 스트레이트 플러시, 포카드, 풀하우스, 플러시, 스트레이트, 트리플, 투 페어, 원 페어, 하이 카드 순이에요. 로열 플러시는 가장 높은 스트레이트 플러시예요.",
              "Hand types from strongest to weakest: straight flush, four of a kind, full house, flush, straight, three of a kind, two pair, one pair, high card. A royal flush is the highest straight flush.", aliases: ["원 페어", "투 페어", "트리플", "스트레이트", "플러시", "풀하우스", "포카드", "하이 카드", "pair", "two pair", "trips", "straight", "flush", "full house", "four of a kind", "high card", "로열 플러시"]),
        entry("kicker", "키커", "Kicker",
              "같은 족보를 비교할 때 승부를 가르는 나머지 카드예요. 같은 페어라면 페어 밖의 높은 카드부터 비교해요. 가장 좋은 다섯 장에 든 카드만 따져요. 투 페어의 두 번째 페어나 풀하우스의 페어는 키커가 아니에요.",
              "A leftover card that decides between hands of the same type. With equal pairs, compare the highest other card first. Only your best five count. The second pair in two pair or a full house isn't a kicker."),
        entry("tie", "무승부", "Tie · Chop",
              "가장 좋은 다섯 장이 똑같이 강하면 팟을 나눠 가져요. 무늬로는 승부를 가르지 않아요.",
              "Equally strong best fives split the pot. Suits don't break ties.", aliases: ["chop", "split pot", "스플릿 팟"]),
        entry("stack", "스택", "Stack",
              "아직 팟에 넣지 않고 가진 칩이에요. 유효 스택은 두 사람이 서로 걸 수 있는 최대 칩이고, 둘 중 적은 쪽의 스택이에요.",
              "Chips not yet in the pot. The effective stack is the most two players can bet against each other: the smaller stack.", aliases: ["effective stack", "유효 스택"]),
        entry("check", "체크", "Check",
              "더 맞출 금액이 없을 때 칩을 내지 않고 순서를 넘겨요. 누군가 벳해서 맞출 금액이 생기면 체크할 수 없어요.",
              "Pass without paying when there's nothing to match. Once someone bets, you can't check."),
        entry("bet", "벳", "Bet",
              "이번 라운드에서 먼저 칩을 거는 행동이에요. 이미 벳이 있는데 더 올리면 레이즈예요.",
              "Put in the first chips of a round. If there's already a bet, going higher is a raise.", aliases: ["베팅", "betting"]),
        entry("call", "콜", "Call",
              "지금 벳에 맞춰 칩을 내요. 이번 라운드에 이미 낸 칩은 다시 내지 않아요. 스택이 모자라면 남은 칩만 내면 돼요.",
              "Match the current bet. Chips you've already put in this round count toward it. If your stack is short, put in what's left."),
        entry("raise", "레이즈", "Raise",
              "상대 벳을 더 높이는 행동이에요. 이번 라운드에 이미 낸 칩이 있으면 ‘레이즈 총액’과 ‘지금 더 내는 칩’이 달라요.",
              "Make the bet bigger. If you already have chips in this round, the raise-to total and the chips you add now differ."),
        entry("fold", "폴드", "Fold",
              "이번 핸드의 팟을 포기해요. 이미 낸 칩은 돌아오지 않아요.",
              "Give up the pot for this hand. Chips you've already paid don't come back."),
        entry("all-in", "올인", "All-in",
              "남은 스택을 모두 내요. 올인해도 내가 낸 만큼의 팟은 끝까지 겨뤄요. 다른 사람들이 그보다 더 낸 칩은 사이드 팟이 돼요.",
              "Put in all your remaining chips. You still play for the pot your chips match. What others add beyond that is a side pot.", aliases: ["allin"]),
        entry("side-pot", "사이드 팟", "Side pot",
              "스택이 짧은 사람이 올인한 뒤 다른 사람들이 더 낸 칩을 따로 모은 팟이에요. 그 팟에 칩을 낸 사람끼리만 겨뤄요.",
              "A separate pot for the chips others add after a shorter stack is all in. Only the players who paid into it can win it."),
        entry("three-bet", "3벳", "3-bet",
              "레이즈에 다시 레이즈하는 행동이에요. 프리플랍에서는 빅 블라인드를 첫 번째, 오픈 레이즈를 두 번째 벳으로 세서 그다음이 3벳이에요. 플랍 이후에도 이 말을 써요.",
              "A raise over a raise. Preflop, the big blind is the first bet and the opening raise the second, so the next one is a 3-bet. The word is used after the flop too.", aliases: ["3bet", "three bet", "다시 올리기", "쓰리벳"]),
        entry("four-bet", "4벳", "4-bet",
              "3벳에 다시 레이즈하는 행동이에요. 1:1 채점 연습에는 4벳이 없어요.",
              "A raise over a 3-bet. Graded 1:1 practice doesn't include 4-bets.", aliases: ["4bet", "four bet"]),
        entry("streets", "스트리트 · 베팅 라운드", "Street · Betting round",
              "프리플랍, 플랍, 턴, 리버를 각각 스트리트라고 해요. 모두가 낸 칩이 같아지면 다음 공용 카드로 넘어가요.",
              "Preflop, flop, turn and river are each called a street. Once everyone's chips match, the next shared cards come.", aliases: ["프리플랍 · 플랍 · 턴 · 리버", "Preflop · Flop · Turn · River", "street", "포스트플랍", "postflop"]),
        entry("preflop", "프리플랍", "Preflop", "공용 카드가 나오기 전의 베팅 라운드예요.", "The betting round before the flop."),
        entry("flop", "플랍", "Flop", "처음 나온 공용 카드 세 장과 그 뒤의 베팅 라운드예요.", "The first three shared cards and their betting round.", aliases: ["플롭"]),
        entry("turn", "턴", "Turn", "플랍 다음에 나오는 네 번째 공용 카드와 그 뒤의 베팅 라운드예요.", "The fourth shared card, after the flop, and its betting round."),
        entry("river", "리버", "River", "마지막인 다섯 번째 공용 카드와 그 뒤의 베팅 라운드예요.", "The fifth and last shared card and its betting round."),
        entry("range", "레인지", "Range",
              "한 사람이 가질 수 있는 패의 묶음이에요. 카드나 행동을 보고 가능한 패를 좁혀 갈 수 있어요. 앱의 레인지는 공개된 연습 모델이고, 실제 상대의 패를 아는 것은 아니에요.",
              "All the hands a player could have. Cards and actions narrow them down. The app's ranges are published practice models, not a real player's cards."),
        entry("combo", "콤보", "Combo",
              "무늬까지 정해진 실제 카드 두 장의 조합이에요. 보이는 카드를 빼기 전에는 페어 하나에 6콤보, 같은 무늬 조합에 4콤보, 다른 무늬 조합에 12콤보가 있어요.",
              "Two exact cards, suits included. Before you remove the cards you can see, a pair has 6 combos, a suited hand has 4 and an offsuit hand has 12.", aliases: ["combos", "combinations", "카드 조합"]),
        entry("range-notation", "레인지 표기", "Range notation",
              "A·K·Q·J·T는 카드 숫자, s는 같은 무늬, o는 다른 무늬예요. 그냥 AK는 같은 무늬와 다른 무늬를 모두 포함해요. 99+처럼 +는 같은 종류에서 더 높은 패까지 포함해요. 차트의 한 칸은 시작 패 한 종류를 나타내요.",
              "A, K, Q, J and T are ranks, s means suited and o means offsuit. Plain AK covers both. A plus, as in 99+, adds the higher hands of the same kind. Each square on the chart is one starting hand.", aliases: ["notation", "suited", "offsuit", "수티드", "오프수트", "AKs", "AKo", "169"]),
        entry("chen-score", "시작 패 점수 (Chen)", "Hand score (Chen)",
              "빌 첸(Bill Chen)의 어림 규칙으로 시작 패 169종류를 줄 세우는 점수예요. 앱의 차트가 이 순서를 써요. 이길 확률이나 수익을 나타내는 점수는 아니에요.",
              "A score from Bill Chen's rule of thumb that puts the 169 starting hands in order. The app's charts use this order. It isn't a win chance or a profit estimate.", aliases: ["Chen", "Chen score", "starting-hand score", "첸", "첸 점수"]),
        entry("rfi", "RFI · 먼저 레이즈하기", "RFI · Raise first in",
              "앞사람이 모두 폴드한 뒤 내가 처음 레이즈로 참여하는 상황이에요. 앱의 RFI 차트는 자리별 시작 패 기준이고, 모든 게임의 정답은 아니에요.",
              "Everyone folds to you and you raise first. The app's RFI chart is a guide by seat, not the answer for every game.", aliases: ["raise first in", "open raise", "오픈", "오픈 레이즈"]),
        entry("defend-chart", "디펜드 차트", "Defend chart",
              "상대가 먼저 레이즈했을 때 콜·3벳·폴드를 고르는 앱의 기준이에요. 상대의 오픈 폭과 Chen 순서를 쓰고, 내 자리에 따른 차이는 단순화했어요. 차트대로 했다고 꼭 이득이라는 뜻은 아니에요.",
              "The app's guide to a call, 3-bet or fold against a raise. It uses their opening width and the Chen order, and keeps seat differences simple. Following it isn't always profitable.", aliases: ["defend", "디펜드", "시작 패 차트", "starting-hand chart"]),
        entry("equity", "에퀴티", "Equity",
              "남은 카드로 나올 수 있는 모든 경우를 따졌을 때 내가 평균적으로 가져가는 팟의 몫이에요. 무승부로 나눠 받는 몫도 들어가서, 혼자 이길 확률과는 달라요.",
              "Your average share of the pot over every way the remaining cards can come. It includes your share of ties, so it isn't just your chance of winning alone.", aliases: ["equity sense", "팟의 몫"]),
        entry("pot-odds", "팟 오즈", "Pot odds",
              "콜 가격과 콜한 뒤의 전체 팟을 비교해요. 지금 팟에는 상대가 방금 낸 벳도 들어 있어요. 추가 베팅과 수수료가 없다고 치면, 에퀴티가 필요 에퀴티 이상일 때 콜해도 손해가 아니에요.",
              "Compare the price of a call with the pot after you call, including their bet. With no more betting or rake, a call doesn't lose chips if you have the required equity.", aliases: ["potodds", "콜 가격"]),
        entry("required-equity", "필요 에퀴티", "Required equity",
              "콜 금액 ÷ (상대 벳을 포함한 지금 팟 + 내 콜 금액)이에요. 추가 베팅과 수수료가 없다고 치면, 에퀴티가 이 비율과 같을 때 본전이에요. 지금 팟에는 상대 벳이 이미 들어 있으니, 벳을 두 번 더하지 않게 조심하세요.",
              "Your call ÷ (current pot including their bet + your call). With no more betting or rake, you break even when your equity equals this. The current pot already includes their bet, so don't add it twice.", aliases: ["break-even equity", "필요 승률", "needed share", "call or fold", "콜 아니면 폴드"]),
        entry("ev", "EV · 기댓값", "EV · Expected value",
              "같은 상황에서 같은 결정을 여러 번 반복할 때 칩이 평균 얼마나 늘거나 줄어드는지예요. 앱은 지금부터 내고 받는 칩만 따져요. 이미 팟에 낸 칩은 빼므로 폴드의 EV는 0이에요. 한 번의 승패와는 달라요.",
              "The chips a decision wins or loses on average over many repeats. The app counts only chips from now on, not ones you already paid, so folding is worth 0. One hand can turn out differently.", aliases: ["expected value", "기댓값", "기대값"]),
        entry("ev-loss", "EV 손실", "EV loss",
              "가장 높은 EV에서 내가 고른 행동의 EV를 뺀 값이에요. 0bb는 최선, 0.5bb까지는 거의 최선, 2bb까지는 부정확, 그보다 크면 실수예요. 최선만 정답이고, 거의 최선은 근접으로 기록돼요.",
              "The best EV minus the EV of your choice. 0bb is Best choice, up to 0.5bb Near best, up to 2bb Could improve, and more is Costly choice. Only Best choice is correct. Near best counts as close.", aliases: ["EV손실", "best choice", "near best", "최선", "거의 최선", "부정확", "실수"]),
        entry("checkdown", "체크다운 가정", "Checkdown assumption",
              "1:1 채점 연습은 이번 라운드가 끝나면 아무도 더 베팅하지 않는다고 가정해 EV를 비교해요. 리버에는 남은 카드가 없어요. 실제 여러 라운드 전략이나 GTO 해답은 아니에요.",
              "Graded 1:1 practice compares EV as if no one bets again after this round. The river has no cards left to come. It isn't a real multi-round strategy or a GTO solution.", aliases: ["check-down", "추가 베팅 없음"]),
        entry("outs", "아웃", "Outs",
              "보통은 드로우를 완성해 주는 남은 카드를 말해요. 이 앱은 더 엄격해요. 턴에서 상대 패를 보여 주고, 리버 한 장으로 내 다섯 장이 상대를 확실히 이기는 카드만 세요. 무승부가 되거나 여전히 지는 카드는 빼요.",
              "Usually cards that complete a draw. This app is stricter. It shows your opponent's cards on the turn, and only river cards that make your best five win outright count. Ties and losing cards don't.", aliases: ["out", "아웃 카운팅"]),
        entry("draw", "드로우", "Draw",
              "남은 카드로 스트레이트나 플러시를 만들 수 있는 상태예요. 완성해도 질 수 있으니, 완성하는 카드가 모두 이기는 아웃은 아니에요.",
              "A hand that can still become a straight or a flush. It can get there and still lose, so not every such card is a winning out.", aliases: ["flush draw", "straight draw", "플러시 드로우", "스트레이트 드로우", "gutshot", "거샷", "open ended", "OESD"]),
        entry("rule-of-2-4", "룰 오브 2/4", "Rule of 2/4",
              "남은 카드가 한 장이면 아웃 하나에 약 2%, 두 장이면 약 4%로 쳐서 맞을 확률을 어림해요. 정확한 에퀴티는 아니에요. 맞아도 질 수 있고, 안 맞아도 이길 수 있어요.",
              "A quick estimate of hitting: about 2% for each out with one card to come, or 4% with two. It isn't exact equity. You can hit and still lose, or miss and still win.", aliases: ["rule of 2 and 4", "2/4", "2 4 rule"]),
        entry("blocker", "블로커", "Blocker",
              "보이는 카드 때문에 특정 패의 콤보가 줄어드는 효과예요. 콤보를 셀 때는 내 카드와 공용 카드를 모두 빼요.",
              "A card you can see that rules out some combos. When you count combos, leave out your cards and the shared cards."),
        entry("mdf", "MDF · 최소 방어 빈도", "MDF · Minimum defense frequency",
              "상대 벳 전의 팟 ÷ (그 팟 + 상대 벳)으로 구해요. 이론상 내 레인지에서 폴드하지 말아야 하는 비율이에요. 이만큼 지키면, 이길 가능성이 없는 블러프로는 이득을 볼 수 없어요. 패 하나의 정답이나 모든 상대에게 맞는 비율은 아니에요.",
              "Pot before the bet ÷ (that pot + the bet). In theory, this much of your range shouldn't fold. Then a bluff that can't win never profits. It isn't the answer for one hand or for every opponent.", aliases: ["minimum defense frequency", "최소 방어 빈도"]),
        entry("vpip", "VPIP · 자발적 참여 비율", "VPIP · Voluntarily put money in pot",
              "프리플랍에서 스스로 칩을 더 낸 핸드의 비율이에요. 블라인드만 낸 핸드는 세지 않아요. 앱의 상대 정보에 나오는 값은 실제 통계가 아니라 연습용으로 정해 둔 성향이에요.",
              "How often a player chooses to put chips in preflop. Posting a blind doesn't count. In the app's opponent info it's a habit set for practice, not a measured statistic.", aliases: ["voluntarily put in pot", "voluntarily put money in pot"]),
        entry("pfr", "PFR · 프리플랍 레이즈 비율", "PFR · Preflop raise",
              "프리플랍에서 레이즈한 핸드의 비율이에요. 앱에서는 상대마다 미리 정해 둔 값이에요. VPIP에서 이 값을 빼면 콜로만 참여한 핸드의 비율이에요. 실력 순위를 뜻하지는 않아요.",
              "How often a player raises preflop. The app sets it in advance for each opponent. VPIP minus this is how often they just call to join. It isn't a skill ranking.", aliases: ["preflop raise"]),
        entry("archetype", "상대 스타일", "Opponent style",
              "신중형·선별형·공격형·콜 위주형·매우 공격형은 공개된 규칙을 따르는 연습 상대예요. 포커 용어로는 차례대로 Nit·TAG·LAG·Calling Station·Maniac이에요. 자유 플레이의 캐주얼형은 따로 있는 스타일이에요. 이 순서가 실력 순서는 아니에요.",
              "Cautious, Selective, Aggressive, Caller and Very aggressive are practice opponents with published rules. In poker terms they are Nit, TAG, LAG, Calling Station and Maniac. Casual, in free play, is a separate style. This isn't a skill order.", aliases: ["Nit", "TAG", "LAG", "Calling Station", "Maniac", "Casual", "캐주얼형", "신중형", "선별형", "공격형", "콜 위주형", "매우 공격형"]),
        entry("gto", "GTO · 게임 이론 최적 전략", "GTO · Game theory optimal",
              "상대가 대응을 바꿔도 약점을 이용당하지 않는 균형 전략이에요. 이 앱의 차트와 단순한 모델은 GTO 해답이 아니에요.",
              "A balanced strategy no opponent can exploit by adjusting. The app's charts and simple models aren't GTO solutions.", aliases: ["game theory optimal", "균형 전략"]),
        entry("hit-frequency", "레인지 적중 빈도", "Range hit frequency",
              "정해진 레인지가 지금 보드에서 노페어·드로우·페어 등을 얼마나 자주 만드는지 보는 연습이에요. 패 하나의 에퀴티와는 달라요.",
              "How often a set range ends up with no pair, a draw or a pair on this board. It's not the same as one hand's equity.", aliases: ["hit frequency", "레인지 적중률"]),
        entry("action-read", "행동으로 레인지 좁히기", "Action read",
              "상대의 공개된 규칙을 보고, 방금 한 행동이 나올 수 있는 패만 남기는 연습이에요. 콤보 수와 전체 레인지에서 차지하는 비율은 따로 봐요. 실제 상대의 속마음을 알아내는 기능은 아니에요.",
              "Keep only hands that make this move under your opponent's published rules. A combo count isn't a share of the range. This drill can't read a real player's mind.", aliases: ["action read", "행동 읽기", "레인지 좁히기"]),
        entry("range-advantage", "레인지 어드밴티지", "Range advantage",
              "지금 보드에서 두 레인지 중 어느 쪽이 평균적으로 유리한지 비교해요. 앱은 두 레인지의 에퀴티와 패 종류를 보고, 표본으로 계산할 때도 있어요. 평균이 앞선다고 가장 강한 패까지 더 많은 것은 아니에요.",
              "Which of two ranges is stronger on average on this board. The app compares equity and hand types, sometimes from samples. Being ahead on average doesn't mean more of the strongest hands.", aliases: ["range advantage", "레인지 우위", "nut advantage", "넛 어드밴티지"]),
        entry("grade-bands", "채점 결과", "Answer grades",
              "답마다 ‘정확’, ‘근접’, ‘다시 살펴볼까요?’ 중 하나가 나와요. 고르거나 정확히 세는 문제와 어림하는 문제는 기준이 달라요. 근접은 정답으로 세지 않아요. EV 문제에는 최선·거의 최선·부정확·실수 표시도 함께 나와요.",
              "Each answer gets Exact, Close or Review this one. Estimates are judged differently from exact answers. Close isn't correct. EV questions add Best choice, Near best, Could improve or Costly choice.", aliases: ["grade bands", "exact", "spot-on", "close", "review", "정확", "근접", "다시 살펴볼까요?"]),
        entry("calibration", "추정 감각 · 캘리브레이션", "Calibration",
              "어림한 값과 자신 있게 잡은 범위가 실제 결과와 얼마나 잘 맞는지 살펴봐요. 90% 구간은 여러 문제를 풀었을 때 열에 아홉은 정답이 들어가도록 잡는 범위예요. 아웃·콤보처럼 정확히 세는 문제는 넣지 않아요.",
              "How well your estimates and ranges match the real answers. Over many questions, a 90% range should hold the answer about nine times in ten. Exact counts like outs or combos aren't used.", aliases: ["90%", "interval", "90% 구간", "신뢰 구간", "Winkler"]),
        entry("review", "복습 · 간격 반복", "Review · Spaced repetition",
              "배운 내용을 시간이 지난 뒤 다시 떠올리는 연습이에요. 앱은 답한 기록으로 다음 복습 시점을 계산해요. 이때 쓰는 계산 방식을 FSRS라고 불러요.",
              "Recalling what you learned after some time has passed. The app uses your answers to decide when the next review comes. The method is called FSRS.", aliases: ["spaced repetition", "FSRS", "복습 일정"]),
        entry("mastery", "기술 단계", "Skill stages",
              "기술마다 막 시작, 익히는 중, 능숙, 숙달 순으로 올라가는 단계예요. 레슨 통과와는 별개이고, 도움 없이 푼 결과와 도전 결과로 올라가요. 나중에 틀려도 얻은 단계는 내려가지 않아요. 정확한 조건은 공부 방법에 있어요.",
              "Skills go from Just started to Getting familiar, Strong and Mastered, separately from lessons. Challenges and answers without help raise them. Misses never lower them. See How learning works.", aliases: ["숙달", "능숙", "익숙", "시도", "Strong", "Mastered", "Familiar", "Tried", "막 시작", "익히는 중", "Just started", "Getting familiar"]),
    ]

    private static func normalized(_ value: String) -> String {
        let folded = value.folding(options: [.caseInsensitive, .diacriticInsensitive],
                                   locale: Locale(identifier: "en_US_POSIX"))
        return String(String.UnicodeScalarView(folded.unicodeScalars.filter(CharacterSet.alphanumerics.contains)))
    }

    private static func names(of entry: GlossaryEntry) -> [String] {
        [entry.id, entry.name.korean, entry.name.english] + entry.aliases
    }

    static func entry(for term: String) -> GlossaryEntry? {
        // Prefer stable IDs, then exact bilingual names, then aliases.
        if let exact = entries.first(where: { $0.id == term }) { return exact }
        let key = normalized(term)
        guard !key.isEmpty else { return nil }
        return entries.first { normalized($0.id) == key }
            ?? entries.first { normalized($0.name.korean) == key || normalized($0.name.english) == key }
            ?? entries.first { $0.aliases.contains { normalized($0) == key } }
    }

    static func search(_ query: String) -> [GlossaryEntry] {
        guard !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return entries }
        let key = normalized(query)
        guard !key.isEmpty else { return [] }
        return entries.filter { names(of: $0).contains { normalized($0).contains(key) } }
    }
}

struct LearningGuideTopic: Identifiable {
    let id: String
    let title: ReferenceText
    let paragraphs: [ReferenceText]
    let termIDs: [String]
}

enum LearningGuideContent {
    static let topics: [LearningGuideTopic] = [
        LearningGuideTopic(id: "lessons", title: ReferenceText("풀이를 보고, 직접 풀어요", "Watch, then try it"), paragraphs: [
            ReferenceText("레슨은 풀이 예시로 시작해요. 예시를 본 다음에는 직접 답을 고르고, 맞았는지와 그 이유를 바로 확인해요. 틀린 문제는 레슨이 끝날 때 한 번 더 풀어요.",
                          "A lesson starts with a worked example. Then you pick an answer and see right away if it's right, and why. Questions you miss come back at the end."),
            ReferenceText("홀덤은 내 카드와 공용 카드 중 가장 좋은 다섯 장으로 겨루는 게임이에요. 모르는 말이나 기본 규칙은 용어집에서 찾아보세요.",
                          "In Hold'em, the best five from your cards and the shared cards wins. Look up new words and basic rules in the glossary.")
        ], termIDs: ["hand", "showdown"]),
        LearningGuideTopic(id: "steps", title: ReferenceText("레슨은 차례대로 열려요", "Lessons open in order"), paragraphs: [
            ReferenceText("배우기에는 지금 할 레슨이 하나 보여요. 끝내면 다음 레슨이 열려요. 몇 문제를 틀려도 다음 레슨으로 갈 수 있어요.",
                          "Learn shows the one lesson to do now. Finish it and the next one opens. A few misses won't hold you back."),
            ReferenceText("전체 과정에서 모든 단원과 지난 결과를 볼 수 있어요. 선택 공부에는 복습, 더 깊이 배우는 레슨, 기술 연습이 있어요. 건너뛰어도 과정은 그대로 이어져요.",
                          "Course shows every unit and your past results. Extra study has reviews, deeper lessons and skill practice. You can skip them and the course still goes on.")
        ], termIDs: ["position", "range"]),
        LearningGuideTopic(id: "passing", title: ReferenceText("기술 연습의 통과 기준", "Passing skill practice"), paragraphs: [
            ReferenceText("기술 연습의 레슨과 도전은 전체의 3분의 2 이상을 도움 없이 맞히면 통과해요. 3문제면 \(PassMark.required(questions: 3))개, 5문제면 \(PassMark.required(questions: 5))개를 맞혀야 해요. ‘근접’은 맞힌 문제로 세지 않아요.",
                          "To pass a lesson or challenge in skill practice, get at least two thirds right without help: \(PassMark.required(questions: 3)) of 3, or \(PassMark.required(questions: 5)) of 5. Close doesn't count as right."),
            ReferenceText("통과하지 못하면 새 카드로 다시 풀거나, 풀이를 보거나, 그냥 넘어가도 돼요. 넘어간 레슨은 통과로 세지 않아요. 한 번 통과한 기록은 나중에 틀려도 남아요.",
                          "If you don't pass, retry with new cards, read the explanation or move on. Moving on doesn't count as a pass. Once you've passed, later misses don't undo it.")
        ], termIDs: ["grade-bands"]),
        LearningGuideTopic(id: "help", title: ReferenceText("찾아봐도 괜찮아요", "It's fine to look it up"), paragraphs: [
            ReferenceText("용어집과 기술 설명은 언제든 볼 수 있어요. 답을 고르기 전에 봐도 스스로 푼 답으로 기록해요. 닫으면 풀던 문제로 그대로 돌아와요.",
                          "Open the glossary or a skill explanation any time. Your answer still counts as your own. Close it to return to your question."),
            ReferenceText("계산을 대신해 주는 힌트나 선택을 알려 주는 코칭을 쓰면 도움받은 문제로 남아요. 이런 문제는 공부한 결정 수에는 들어가지만 통과, 정확도, 복습 일정에는 쓰지 않아요. 능숙이나 숙달로 올라가는 데도 세지 않아요.",
                          "A hint that does the math, or advice on what to choose, marks a question as assisted. It counts as studied, but not toward passing, accuracy, reviews, Strong or Mastered."),
            ReferenceText("따라 풀기와 풀이 예시는 함께 배우는 문제라서 점수에 넣지 않아요. 여기서 방법을 익히고 다음 문제에 써 보세요.",
                          "Guided questions and worked examples aren't scored. Use them to learn the method, then try it on the next question.")
        ], termIDs: ["combo", "outs"]),
        LearningGuideTopic(id: "challenges-review", title: ReferenceText("복습과 도전", "Reviews and challenges"), paragraphs: [
            ReferenceText("마친 레슨은 새 문제로 다시 풀 수 있어요. 배우기에 복습이 나타나면 배운 내용을 다시 떠올리기 좋은 때예요.",
                          "You can redo a finished lesson with new questions. When a review shows up on Learn, it's a good time to do it."),
            ReferenceText("기술 연습의 복습은 복습할 때가 된 기술을 최대 \(ReviewQueue.sessionLimit)개 골라 한 문제씩 내요. 다음 날짜는 답한 기록으로 정해요(FSRS 방식). 문제는 통과한 가장 높은 단계에서 나와요. 도움받은 답은 다음 날짜를 바꾸지 않아요.",
                          "A skill review covers up to \(ReviewQueue.sessionLimit) skills that are due, one question each. Your answers set the next date (FSRS). Questions use the highest step you've passed. Assisted answers don't move the date."),
            ReferenceText("도전은 한 묶음의 여러 기술을 섞어서 내요. 통과 기준은 레슨과 같아요. 능숙한 기술을 숙달로 올리려면 도전에서 맞혀야 해요.",
                          "A challenge mixes skills from one group and has the same pass mark. It's also how a Strong skill moves up to Mastered.")
        ], termIDs: ["review", "mastery"]),
        LearningGuideTopic(id: "progress", title: ReferenceText("기록과 기술 단계", "Records and skill stages"), paragraphs: [
            ReferenceText("‘공부한 결정’은 도움받은 답과 1:1 채점 연습의 선택도 세요. 자유 플레이의 핸드 수는 아니에요. 정확도는 도움 없이 정확히 맞힌 답으로 계산해요. 기술 단계는 막 시작, 익히는 중, 능숙, 숙달 순으로 올라가요.",
                          "Decisions studied includes assisted and graded 1:1 answers, not free-play hands. Accuracy counts exact answers without help. Skills move from Just started to Getting familiar, Strong and Mastered."),
            ReferenceText("익히는 중은 누적 정확도 70% 이상이 기준이에요. 능숙은 이 정확도에 더해, 2단계 이상 세션에서 그 기술 문제를 혼자 모두 맞혀야 해요. 1단계만 있는 기술은 1단계가 기준이에요. 숙달은 능숙인 기술의 최고 단계 도전에서 그 기술 문제를 혼자 모두 맞히고, 능숙이 된 뒤 12시간 이상 지나야 해요. 얻은 기술 단계는 내려가지 않아요.",
                          "Getting familiar takes 70% accuracy overall. Strong also takes a session at Step 2 or higher with every question on that skill right, on your own. If a skill has only Step 1, that counts. Mastered takes a top-step challenge done the same way, 12 hours or more after Strong. Stages never go down."),
            ReferenceText("기술 단계는 앱에서 공부한 기록이지 실력 인증은 아니에요. 기록은 이 기기에만 저장돼요. 저장하지 못했다는 안내가 나오면 앱을 닫기 전에 다시 저장하거나 설정에서 백업 파일을 만들어 두세요.",
                          "Stages show what you've studied in the app, not a certified level. Progress is saved only on this device. If a save fails, save again or back up in Settings before closing the app.")
        ], termIDs: ["mastery", "grade-bands"]),
        LearningGuideTopic(id: "tables", title: ReferenceText("자유 플레이와 1:1 연습", "Free play and 1:1 practice"), paragraphs: [
            ReferenceText("자유 플레이에서는 두 명에서 네 명까지 연습용 칩으로 쳐요. 컴퓨터의 규칙은 모두 공개돼 있고, 끝난 핸드는 돌아볼 수 있어요.",
                          "In free play, two to four players use practice chips. The computers' rules are published, and you can review hands."),
            ReferenceText("내 선택은 모두 초보자 차트와 비교해 주지만 점수로 남기지는 않아요. 좋은 선택을 해도 한 핸드는 질 수 있어요.",
                          "Your choices are compared with the beginner chart, not scored. A good choice can still lose the hand."),
            ReferenceText("1:1 채점 연습에는 따로 정한 기준이 있어요. 프리플랍은 공개된 디펜드 차트가 정답이에요. 그 뒤에는 이번 라운드가 끝나면 아무도 더 베팅하지 않는다고 가정하고(체크다운), 기댓값(EV)이 가장 높은 선택이 정답이에요.",
                          "Graded 1:1 practice has its own rules. Preflop, the published defend chart is the answer. After that, the app assumes no bets after this round (checkdown), and the best expected value (EV) is right."),
            ReferenceText("공부한 결정 수에는 더하지만 정확도, 복습 일정, 기술 단계는 바꾸지 않아요. 모든 게임의 정답이나 GTO 해답은 아니에요.",
                          "Choices count as studied but don't change accuracy, reviews or skill stages. It isn't GTO or right for every game.")
        ], termIDs: ["defend-chart", "ev", "ev-loss", "checkdown", "gto"]),
    ]
}
