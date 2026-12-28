// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import SwiftUI
import GlassTableEngine
import GlassTableDrills

struct PlayingCardView: View {
    @Environment(\.learningLanguage) private var language
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.tableFelt) private var felt
    static let canonicalSize: CGFloat = 68
    static func cornerRadius(for size: CGFloat) -> CGFloat { size * 0.07 }

    /// How much of the face is card stock. On the felt a card can stand for a result (D84):
    /// whole for a win, its lower half for a tie, only its edge for a loss.
    enum Stock { case whole, lowerHalf, edge }

    let card: Card
    var size: CGFloat = canonicalSize
    var dead: Bool = false
    var faceDown: Bool = false
    var stock: Stock = .whole

    private static let ranks = ["2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K", "A"]
    private static let suitSymbols = ["suit.club.fill", "suit.diamond.fill",
                                      "suit.heart.fill", "suit.spade.fill"]
    private var rank: String { Self.ranks[card.rank - 2] }
    private var suitSymbol: String { Self.suitSymbols[card.suit] }
    private var ink: Color { card.suit == 1 || card.suit == 2 ? GT.cardSuitRed : GT.cardInk }

    var body: some View {
        Group {
            if faceDown { back } else { face }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(faceDown
                            ? language.text("공개되지 않은 카드", "Face-down card")
                            : "\(card.spoken(in: language))\(dead ? language.text(", 제외", ", excluded") : "")")
    }

    /// D77, D85: the one card back for everyone, a double border on the table felt's dark
    /// shade inside a margin of card stock. Seats use the same dark shade, so without the
    /// margin a face-down card reads as an empty outline. Only the panel follows the felt;
    /// faces never do.
    private var back: some View {
        let line: CGFloat = max(0.75, size * 0.0128)
        let margin: CGFloat = max(1.5, size * 0.05)
        let stock = RoundedRectangle(cornerRadius: Self.cornerRadius(for: size))
        return stock.fill(GT.cardFace)
            .overlay(RoundedRectangle(cornerRadius: size * 0.043).fill(felt.deepColor).padding(margin))
            .overlay(backLine(radius: size * 0.03, opacity: 0.35, width: line, inset: margin + size * 0.04))
            .overlay(backLine(radius: size * 0.018, opacity: 0.18, width: max(0.5, line * 0.67),
                              inset: margin + size * 0.083))
            .overlay(stock.strokeBorder(GT.cardEdge, lineWidth: edgeWidth))
            .frame(width: size * 0.72, height: size)
    }

    private func backLine(radius: CGFloat, opacity: Double, width: CGFloat, inset: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: radius)
            .strokeBorder(GT.onTable.opacity(opacity), lineWidth: width)
            .padding(inset)
    }

    private var edgeWidth: CGFloat { colorScheme == .dark ? 0.6 : 1 }

    private var face: some View {
        let shape = RoundedRectangle(cornerRadius: Self.cornerRadius(for: size))
        return VStack(spacing: size * 0.035) {
            Text(rank)
                .font(GT.fixed(size * 0.34))
                .lineLimit(1)
                .fixedSize()
                .frame(maxWidth: .infinity, alignment: .center)
                .foregroundStyle(stock == .whole ? ink : GT.onTable)
            Image(systemName: suitSymbol)
                .symbolRenderingMode(.monochrome)
                .font(.system(size: size * 0.38, weight: .semibold))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .foregroundStyle(stock == .edge ? GT.onTable : ink)
        }
        .padding(.horizontal, size * 0.085)
        .padding(.top, size * 0.045)
        .padding(.bottom, size * 0.08)
        .frame(width: size * 0.72, height: size)
        .background {
            switch stock {
            case .whole: shape.fill(GT.cardFace)
            case .lowerHalf:
                // The rank stays on the felt and the suit sits on the card.
                shape.fill(GT.cardFace).mask(alignment: .bottom) { Rectangle().frame(height: size * 0.54) }
            case .edge: Color.clear
            }
        }
        .overlay {
            shape.strokeBorder(stock == .whole ? GT.cardEdge : GT.cardFace.opacity(0.7),
                               lineWidth: stock == .whole ? edgeWidth : 1)
        }
        .overlay {
            if dead {
                Rectangle().fill(GT.cardInk).frame(height: 2)
                    .padding(.horizontal, size * 0.1)
            }
        }
        .opacity(dead ? 0.55 : 1)
    }

}

#if DEBUG
struct PlayingCardDeckSpecimen: View {
    private var ranks: [Int] {
        ProcessInfo.processInfo.environment["GT_DEMO_CARD_DECK"] == "high"
            ? [14, 13, 12, 11, 10, 9, 8]
            : [2, 3, 4, 5, 6, 7, 8]
    }

    var body: some View {
        ScrollView([.horizontal, .vertical]) {
            VStack(alignment: .leading, spacing: GT.Space.related) {
                ForEach(0 ..< 4, id: \.self) { suit in
                    HStack(spacing: 8) {
                        ForEach(ranks, id: \.self) { rank in
                            PlayingCardView(card: Card(rank: rank, suit: suit))
                        }
                    }
                }
                HStack(spacing: 8) {
                    PlayingCardView(card: Card(rank: 14, suit: 2), dead: true)
                    PlayingCardView(card: Card(rank: 14, suit: 3), faceDown: true)
                }
            }
            .padding()
        }
        .background(GT.felt)
    }
}
#endif

#Preview {
    HStack {
        PlayingCardView(card: Card("Ah")!)
        PlayingCardView(card: Card("Ks")!)
        PlayingCardView(card: Card("2h")!, dead: true)
    }
    .padding()
    .background(GT.felt)
}
