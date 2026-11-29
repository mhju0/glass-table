// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import SwiftUI
import GlassTableDrills

struct ShowdownKickerPracticeView: View {
    private enum ScrollTarget: Hashable { case verdict }

    @Environment(\.learningLanguage) private var language
    @Environment(\.dismiss) private var dismiss
    @AccessibilityFocusState private var verdictFocused: Bool
    @State private var answer: Int?
    let spot: ShowdownSpot

    private var choices: [String] {
        language == .korean ? ["내가 이김", "상대가 이김", "무승부"] : ["I win", "Opponent wins", "Tie"]
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    practiceContent
                }
                .onChange(of: answer) { _, answer in
                    guard answer != nil else { return }
                    proxy.scrollTo(ScrollTarget.verdict, anchor: .top)
                }
            }
            .background(FeltBackground())
            .gtChrome(leading: {
                ChromeTextButton(title: language.text("결과로 돌아가기", "Back to result")) { dismiss() }
                    .accessibilityIdentifier("showdown-practice-return")
            })
            .gtSheetSurface()
        }
    }

    private var practiceContent: some View {
        VStack(alignment: .leading, spacing: GT.Space.related) {
            Text(language.text("연습 한 문제", "One practice hand"))
                .font(GT.title(24)).foregroundStyle(GT.onFelt)
                .accessibilityAddTraits(.isHeader)
            Text(language.text("레슨 점수에는 반영하지 않아요.", "This hand does not count toward your lesson score."))
                .font(GT.body(16)).foregroundStyle(GT.onFeltSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Text(language.text("가장 좋은 다섯 장으로 누가 이길까요?", "Who wins with their best five cards?"))
                .font(GT.title(GT.Typography.questionSize)).foregroundStyle(GT.onFelt)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("showdown-practice-question")
            ThreeRegionCardTable(opponent: spot.villain, board: spot.board, hero: spot.hero,
                                 sideBySide: true)
            if let answer {
                let grade = gradeShowdown(answer: answer, spot: spot, language: language)
                VerdictRow(band: grade.band, mine: choices[answer], correct: choices[grade.winner])
                    .accessibilityIdentifier("showdown-practice-verdict")
                    .accessibilityFocused($verdictFocused)
                    .id(ScrollTarget.verdict)
                    .onAppear { verdictFocused = true }
                BestFiveComparison(pair: BestFivePair(spot))
                    .gtInset(GT.Space.card, firstText: .semibold(13))
                    .gtCard(radius: GT.Radius.panel)
            } else {
                VStack(spacing: GT.Space.compact) {
                    ForEach(choices.indices, id: \.self) { index in
                        GTChoiceButton(title: choices[index]) {
                            if answer == nil { answer = index }
                        }
                        .accessibilityIdentifier("showdown-practice-choice-\(index)")
                    }
                }
            }
        }
        .gtContentEdge()
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
