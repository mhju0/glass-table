// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import SwiftUI
import GlassTableEngine
import GlassTableDrills

/// A small oval table for "whose cards are these?" questions. Nothing on it says
/// "my cards" or "shared cards": the opponent's face-down pair sits at the top, the
/// middle holds the dealt cards and dashed slots for the rest, and the learner's two
/// cards sit at the bottom by their seat. The learner answers by tapping cards.
struct CardOwnershipTable: View {
    @Environment(\.learningLanguage) private var language
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let attempt: CardOwnershipAttempt
    var enabled = true
    let onToggle: (Card) -> Void

    @State private var shakes: CGFloat = 0

    private static let cardSize: CGFloat = 62
    private static let gap: CGFloat = 6
    private var pick: CardOwnershipPick { attempt.pick }

    private var wrong: Set<Card> {
        if case let .wrong(cards) = attempt.phase { return cards }
        return []
    }

    var body: some View {
        VStack(spacing: 10) {
            opponent
            VStack(spacing: 6) {
                tag(boardLabel.text, tone: boardLabel.tone)
                    .opacity(boardLabel.text.isEmpty ? 0 : 1)
                    .accessibilityHidden(boardLabel.text.isEmpty)
                board
            }
            VStack(spacing: 6) {
                seatCards
                tag(seatLabel.text, tone: seatLabel.tone)
            }
        }
        .padding(.top, 26)
        .padding(.bottom, 30)
        .padding(.horizontal, 28)
        .frame(maxWidth: .infinity)
        .background { felt }
        .onChange(of: wrong) { _, cards in
            guard !cards.isEmpty, !reduceMotion else { return }
            withAnimation(.linear(duration: 0.36)) { shakes += 1 }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("ownership-table")
    }

    private var felt: some View {
        Ellipse()
            .fill(LinearGradient(colors: [GT.tableFeltLight, GT.tableFelt, GT.tableFeltDeep],
                                 startPoint: .top, endPoint: .bottom))
            .overlay(Ellipse().strokeBorder(GT.diagramCardEdge, lineWidth: 6))
            .accessibilityHidden(true)
    }

    // MARK: Seats

    private var opponent: some View {
        VStack(spacing: 4) {
            Text(CardOwnershipPick.opponentName(in: language))
                .font(GT.semibold(12)).foregroundStyle(GT.onTable)
                .fixedSize(horizontal: false, vertical: true)
                .gtTablePartTextCap()
            HStack(spacing: 3) {
                ForEach(0..<2, id: \.self) { _ in
                    PlayingCardView(card: Card(rank: 2, suit: 0), size: 40, faceDown: true)
                }
            }
            .accessibilityHidden(true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(language.text("\(CardOwnershipPick.opponentName(in: language)) 자리, 뒤집힌 카드 2장",
                                          "\(CardOwnershipPick.opponentName(in: language))'s seat, 2 face-down cards"))
    }

    private var board: some View {
        HStack(spacing: Self.gap) {
            ForEach(pick.shared, id: \.self) { card($0) }
            ForEach(pick.shared.count..<5, id: \.self) { _ in emptySlot }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(language.text("테이블 가운데", "Middle of the table"))
        .accessibilityIdentifier("ownership-middle")
    }

    private var seatCards: some View {
        HStack(spacing: Self.gap) {
            ForEach(pick.mine, id: \.self) { card($0) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(language.text("내 자리", "Your seat"))
        .accessibilityIdentifier("ownership-seat")
    }

    private var emptySlot: some View {
        RoundedRectangle(cornerRadius: PlayingCardView.cornerRadius(for: Self.cardSize))
            .strokeBorder(GT.tableHairline, style: StrokeStyle(lineWidth: 1.25, dash: [4, 3]))
            .frame(width: Self.cardSize * 0.72, height: Self.cardSize)
            .accessibilityHidden(true)
    }

    // MARK: Cards

    private enum Mark { case none, picked, right, wrong }

    private func mark(_ card: Card) -> Mark {
        if wrong.contains(card) { return .wrong }
        guard attempt.picked.contains(card) else { return .none }
        return attempt.phase == .correct ? .right : .picked
    }

    private func card(_ card: Card) -> some View {
        let mark = mark(card)
        let lifted = mark == .picked
        let shape = RoundedRectangle(cornerRadius: PlayingCardView.cornerRadius(for: Self.cardSize))
        let edge: Color? = switch mark {
        case .none: nil
        case .picked: GT.actionFill
        case .right: GT.tableRight
        case .wrong: GT.tableWrong
        }
        let face = PlayingCardView(card: card, size: Self.cardSize)
            .overlay { if let edge { shape.strokeBorder(edge, lineWidth: 3.5) } }
            .shadow(color: .black.opacity(lifted ? 0.35 : 0), radius: 4, y: 3)
            .offset(y: lifted ? -7 : 0)
            .modifier(Shake(travel: 5, shakes: mark == .wrong ? shakes : 0))
            .animation(reduceMotion ? nil : GT.Motion.change, value: lifted)
            .frame(minWidth: 44, minHeight: 44)
        return Button { onToggle(card) } label: {
            face.contentShape(Rectangle())
        }
        .buttonStyle(CardFaceButtonStyle())
        .disabled(!enabled || attempt.phase != .picking)
        .accessibilityLabel(card.spoken(in: language))
        .accessibilityValue(spokenState(mark))
        .accessibilityAddTraits(attempt.picked.contains(card) ? .isSelected : [])
        .accessibilityIdentifier("ownership-card-\(card.description)")
    }

    private func spokenState(_ mark: Mark) -> String {
        switch mark {
        case .none: language.text("선택 안 함", "Not selected")
        case .picked: language.text("선택함", "Selected")
        case .right: language.text("선택함, 정답", "Selected, right")
        case .wrong: language.text("선택함, 틀림. ", "Selected, wrong. ") + pick.wrongLabel(count: 1, in: language)
        }
    }

    // MARK: Labels

    private enum Tone { case plain, right, wrong }

    /// The label over the middle: the answer's reason once checked, nothing before.
    private var boardLabel: (text: String, tone: Tone) {
        switch attempt.phase {
        case .picking: return ("", .plain)
        case .correct: return (language.text("모두가 같이 써요", "Everyone uses these"), .right)
        case .wrong(let cards):
            let here = cards.intersection(pick.shared).count
            return here > 0 ? (pick.wrongLabel(count: here, in: language), .wrong) : ("", .plain)
        }
    }

    private var seatLabel: (text: String, tone: Tone) {
        switch attempt.phase {
        case .picking: return (language.text("나", "You"), .plain)
        case .correct: return (language.text("나만 써요", "Only you"), .right)
        case .wrong(let cards):
            let here = cards.intersection(pick.mine).count
            return here > 0 ? (pick.wrongLabel(count: here, in: language), .wrong)
                : (language.text("나", "You"), .plain)
        }
    }

    private func tag(_ text: String, tone: Tone) -> some View {
        let edge: Color = switch tone {
        case .plain: .clear
        case .right: GT.tableRight
        case .wrong: GT.tableWrong
        }
        return Text(text.isEmpty ? " " : text)
            .font(GT.semibold(12)).foregroundStyle(GT.cardInk)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 9).padding(.vertical, 3)
            .background(GT.cardFace, in: Capsule())
            .overlay(Capsule().strokeBorder(edge, lineWidth: 1.5))
            .gtTablePartTextCap()
    }
}

/// A short side-to-side shake for a wrong card. Reduce Motion skips it at the caller.
private struct Shake: GeometryEffect {
    var travel: CGFloat
    var shakes: CGFloat
    var animatableData: CGFloat {
        get { shakes }
        set { shakes = newValue }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: travel * sin(shakes * .pi * 4), y: 0))
    }
}

/// Dots that fill as the learner picks: "1 of 2".
struct CardOwnershipPips: View {
    @Environment(\.learningLanguage) private var language
    let picked: Int
    let required: Int

    var body: some View {
        HStack(spacing: 6) {
            HStack(spacing: 5) {
                ForEach(0..<required, id: \.self) { index in
                    Circle()
                        .fill(index < picked ? GT.actionFill : Color.clear)
                        .overlay(Circle().strokeBorder(GT.actionEdge, lineWidth: 1.5))
                        .frame(width: 12, height: 12)
                }
            }
            .accessibilityHidden(true)
            Text(language.text("\(required)장 중 \(picked)장", "\(picked) of \(required)"))
                .font(GT.body(14).monospacedDigit()).foregroundStyle(GT.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(language.text("\(required)장 중 \(picked)장 골랐어요", "\(picked) of \(required) picked"))
        .accessibilityIdentifier("ownership-pips")
    }
}

/// "Right!" or "Not quite" with two short lines.
struct CardOwnershipFeedback<Focus: Hashable>: View {
    @Environment(\.learningLanguage) private var language
    let pick: CardOwnershipPick
    let correct: Bool
    let focus: AccessibilityFocusState<Focus?>.Binding
    let focusValue: Focus
    let identifier: String
    var retriesArePractice = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: GT.Radius.panel)
        VStack(alignment: .leading, spacing: 4) {
            Text(correct ? language.text("맞았어요!", "Right!") : language.text("다시 살펴봐요", "Not quite"))
                .font(GT.title(20))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused(focus, equals: focusValue)
                .accessibilityIdentifier(identifier)
            Text(pick.feedback(correct: correct, in: language))
                .font(GT.body(15))
                .lineSpacing(GT.Typography.bodyLineSpacing)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("\(identifier)-detail")
            if retriesArePractice {
                Text(language.text("여기서 다시 풀어도 점수는 그대로예요.",
                                   "Practice here does not change your score."))
                    .font(GT.body(15))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .foregroundStyle(correct ? GT.supportInk : GT.retryInk)
        .padding(GT.Space.card)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(correct ? GT.supportFill : GT.retryFill, in: shape)
        .overlay(shape.strokeBorder(correct ? GT.supportEdge : GT.retryEdge, lineWidth: 1))
    }
}

/// The bottom button for a card pick: Check, then Next (green) or Try again (red).
struct CardOwnershipDockButton: View {
    @Environment(\.learningLanguage) private var language
    @Environment(\.isEnabled) private var isEnabled
    let phase: CardOwnershipAttempt.Phase
    var nextTitle: String? = nil
    let action: () -> Void

    var body: some View {
        switch phase {
        case .picking:
            PrimaryCTAButton(title: language.text("확인", "Check"), action: action)
        case .correct:
            filled(nextTitle ?? language.text("다음", "Next"), fill: GT.green)
        case .wrong:
            if let nextTitle {
                filled(nextTitle, fill: GT.green)
            } else {
                filled(language.text("다시 해 보기", "Try again"), fill: GT.suitRed)
            }
        }
    }

    private func filled(_ title: String, fill: Color) -> some View {
        let shape = RoundedRectangle(cornerRadius: GT.Radius.control, style: .continuous)
        return Button(action: action) {
            Text(title).font(GT.title(GT.Typography.buttonSize))
                .foregroundStyle(GT.onCTA)
                .padding(.vertical, 16)
                .frame(maxWidth: .infinity, minHeight: 54)
                .background(fill, in: shape)
                .opacity(isEnabled ? 1 : 0.5)
        }
        .buttonStyle(GTPress())
    }
}

/// Keeps a card's face at full strength while it can't be tapped, so the right and
/// wrong marks after Check read clearly. `.plain` fades disabled cards.
private struct CardFaceButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
    }
}
