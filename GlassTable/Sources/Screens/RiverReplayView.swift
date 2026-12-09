// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import SwiftUI
import GlassTableDrills
import GlassTableEngine

struct RiverReplayView: View {
    @Environment(\.learningLanguage) private var language
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var selection = River.original
    @AccessibilityFocusState private var focusedRiver: River?
    let comparison: RiverReplayComparison

    private enum River: CaseIterable, Identifiable {
        case original, alternate
        var id: Self { self }

        func title(in language: LearningLanguage) -> String {
            switch self {
            case .original: language.text("실제 리버", "Original river")
            case .alternate: language.text("다른 리버", "Alternate river")
            }
        }
    }

    var body: some View {
        let result = outcome(selection)
        VStack(alignment: .leading, spacing: GT.Space.related) {
            Text(language.text("두 사람의 패와 공용 카드 처음 네 장은 그대로예요.",
                               "Both players keep their cards and the first four board cards stay the same."))
                .font(GT.body(15)).foregroundStyle(GT.inkSecondary)

            VStack(alignment: .leading, spacing: GT.Space.related) {
                let seats = textSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: GT.Space.compact))
                    : AnyLayout(HStackLayout(alignment: .top, spacing: GT.Space.related))
                seats {
                    ForEach(Array(result.rows.enumerated()), id: \.offset) { _, hand in
                        VStack(alignment: .leading, spacing: GT.Space.compact) {
                            Text(hand.owner.title(in: language)).font(GT.semibold(13))
                            cardRow(hand.hole, size: 40)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                VStack(alignment: .leading, spacing: GT.Space.compact) {
                    Text(language.text("공용 카드", "Board")).font(GT.semibold(13))
                    cardRow(result.first.board, size: 43, marksRiver: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(GT.Space.card)
            .foregroundStyle(GT.onTable)
            .background(GT.tableFelt, in: RoundedRectangle(cornerRadius: GT.Radius.panel))

            let controls = textSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(spacing: GT.Space.compact))
                : AnyLayout(HStackLayout(spacing: GT.Space.compact))
            controls {
                ForEach(River.allCases) { river in choice(river) }
            }

            VStack(alignment: .leading, spacing: GT.Space.compact) {
                Text(winner(result)).font(GT.title(20))
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("coach-river-winner")
                ForEach(Array(result.rows.enumerated()), id: \.offset) { _, hand in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(hand.owner.title(in: language)).font(GT.semibold(13)).foregroundStyle(GT.inkSecondary)
                        Text(hand.name(in: language)).font(GT.semibold(15))
                        cardRow(hand.used, size: 34)
                    }
                }
                Text(result.why(in: language)).font(GT.body(15))
                    .accessibilityIdentifier("coach-river-why")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(GT.ink)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("coach-river-comparison")
    }

    private func outcome(_ river: River) -> BestFivePair {
        river == .original ? comparison.original : comparison.alternate
    }

    private func winner(_ pair: BestFivePair) -> String {
        switch pair.winner {
        case 0: language.text("내가 이겨요", "You win")
        case 1: language.text("상대가 이겨요", "Opponent wins")
        default: language.text("팟을 나눠요", "Split pot")
        }
    }

    private func cardRow(_ cards: [Card], size: CGFloat, marksRiver: Bool = false) -> some View {
        HStack(spacing: 4) {
            ForEach(Array(cards.enumerated()), id: \.offset) { index, card in
                PlayingCardView(card: card, size: size)
                    .overlay {
                        if marksRiver && index == 4 {
                            RoundedRectangle(cornerRadius: PlayingCardView.cornerRadius(for: size))
                                .strokeBorder(GT.actionEdge, lineWidth: 3)
                        }
                    }
                    .padding(.leading, marksRiver && index == 4 ? 5 : 0)
                    .accessibilityIdentifier(marksRiver ? "coach-river-board-\(index)" : "")
            }
        }
    }

    private func choice(_ river: River) -> some View {
        let selected = selection == river
        let shape = RoundedRectangle(cornerRadius: GT.Radius.control)
        let title = river.title(in: language)
        let card = outcome(river).first.board[4]
        return Button {
            guard !selected else { return }
            selection = river
            // On device, VoiceOver lost focus to the Close button after a switch and its
            // re-read swallowed an immediate announcement: pin focus, then announce.
            focusedRiver = river
            let verdict = winner(outcome(river))
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(700))
                AccessibilityNotification.Announcement(verdict).post()
            }
        } label: {
            VStack(spacing: 2) {
                Text(title).font(GT.semibold(14))
                PlayingCardView(card: card, size: 29).accessibilityHidden(true)
            }
            .foregroundStyle(selected ? GT.actionInk : GT.ink)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 6).padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(selected ? GT.actionFill : GT.glass, in: shape)
            .overlay(shape.strokeBorder(selected ? GT.actionEdge : GT.borderStrong))
            .contentShape(Rectangle())
        }
        .buttonStyle(GTPress())
        .accessibilityLabel("\(title), \(card.spoken(in: language))")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityFocused($focusedRiver, equals: river)
        .accessibilityIdentifier(river == .original ? "coach-river-original" : "coach-river-alternate")
    }
}
