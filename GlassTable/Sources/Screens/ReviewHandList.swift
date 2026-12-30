// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import SwiftUI
import GlassTableDrills
import GlassTableEngine

/// Settled hands to look back on, in the order they were played. Each row holds the cards
/// the learner had, the decision its review opens with and what the hand did to their chips.
struct ReviewHandList: View {
    let hands: [PracticeTableState]
    /// Off where every hand is one worth another look, so the mark would say nothing.
    var marksRisky = true
    let onOpen: (PracticeTableState) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(hands.enumerated()), id: \.element.handID) { index, hand in
                if index > 0 { FeltRule() }
                ReviewHandRow(hand: hand, marksRisky: marksRisky) { onOpen(hand) }
            }
        }
        .padding(.vertical, TableSurface.rail)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { TableFeltSurface() }
    }
}

private struct ReviewHandRow: View {
    @Environment(\.learningLanguage) private var language
    @Environment(\.dynamicTypeSize) private var typeSize
    let hand: PracticeTableState
    let marksRisky: Bool
    let onOpen: () -> Void

    private var cards: [Card] { hand.learnerHole.highCardFirst.compactMap(Card.init) }

    var body: some View {
        let moment = FreeHandReviewHighlight.pick(from: PracticeHandCoach.steps(for: hand))
        let decision = moment.map {
            FreeTableWords.street($0.street, language: language) + " · " + FreeTableWords.choice($0, language: language)
        } ?? language.text("고를 일이 없었어요", "No choice to make")
        let mark = marksRisky && moment?.verdict == .risky
            ? language.text("한 번 더 볼 만해요", "Worth a look") : nil
        let net = hand.review.map {
            FreeTableWords.net($0.endingStacks[0] - $0.startingStacks[0], language: language)
        } ?? ""
        Button(action: onOpen) {
            Group {
                if typeSize.isAccessibilitySize {
                    HStack(spacing: GT.Space.related) {
                        VStack(alignment: .leading, spacing: GT.Space.compact) {
                            holeCards
                            words(decision, mark: mark)
                            chips(net)
                        }
                        Spacer(minLength: 0)
                        chevron
                    }
                } else {
                    HStack(spacing: GT.Space.related) {
                        holeCards
                        // A full-width column, not a spacer: the spacer's own gap would wrap the words.
                        words(decision, mark: mark).frame(maxWidth: .infinity, alignment: .leading)
                        chips(net).layoutPriority(1)
                        chevron
                    }
                }
            }
            .padding(.horizontal, GT.Space.card)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(GTPress())
        .accessibilityLabel(([language.text("\(hand.handNumber + 1)번째 핸드 돌아보기", "Review hand \(hand.handNumber + 1)")]
            + [cards.map { $0.spoken(in: language) }.joined(separator: ", "), decision, net]
            + [mark].compactMap { $0 }).joined(separator: ". "))
        .accessibilityIdentifier("archive-hand-\(hand.handNumber + 1)")
    }

    private var holeCards: some View {
        HStack(spacing: 4) {
            ForEach(cards, id: \.self) { PlayingCardView(card: $0, size: 40) }
        }
    }

    private func words(_ decision: String, mark: String?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(language.text("핸드 \(hand.handNumber + 1)", "Hand \(hand.handNumber + 1)"))
                .font(GT.semibold(15)).foregroundStyle(GT.onTable)
            Text(decision).font(GT.body(14)).foregroundStyle(GT.onTableSecondary)
            if let mark {
                // The coach's own sign for a choice the beginner chart would not make.
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Image(systemName: "arrow.turn.up.right")
                    Text(mark)
                }
                .font(GT.semibold(13)).foregroundStyle(GT.onTable)
            }
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func chips(_ net: String) -> some View {
        Text(net).font(GT.semibold(15).monospacedDigit()).foregroundStyle(GT.onTable)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var chevron: some View {
        Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold))
            .foregroundStyle(GT.onTableSecondary)
    }
}
