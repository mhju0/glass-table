// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import SwiftUI
import GlassTableDrills

/// Label size is independent of segment width. In pot odds, the dashed call's
/// width divided by the full bar is the break-even share.
struct PriceBarView: View {
    @Environment(\.learningLanguage) private var language
    @Environment(\.dynamicTypeSize) private var typeSize

    private struct Segment: Identifiable {
        let label: String
        let bb: Int
        let fill: Color
        var hypothetical = false
        var id: String { label }
    }

    private let segments: [Segment]
    private let usesChips: Bool

    /// 팟 + 상대 벳, plus the hypothetical 콜 when `withCall` — the pot-odds shape.
    /// MDF's bar omits the call: its denominator is only what is already out there.
    /// `callers` who already called the bet (the third pot-odds step) add their chips.
    static func priced(pot: Int, bet: Int, withCall: Bool, callers: Int = 0, usesChips: Bool = false) -> PriceBarView {
        var segs = [Segment(label: "팟", bb: pot, fill: GT.segPot),
                    Segment(label: "벳", bb: bet, fill: GT.segBet)]
        if callers > 0 {
            segs.append(Segment(label: "먼저 콜", bb: bet * callers, fill: GT.segPaidCall))
        }
        if withCall {
            segs.append(Segment(label: "콜", bb: bet, fill: GT.segCall, hypothetical: true))
        }
        return PriceBarView(segments: segs, usesChips: usesChips)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: GT.Space.compact) {
            bar
                .accessibilityHidden(true)
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 4) { key }
            } else {
                FlowRow(spacing: GT.Space.related) { key }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(segments.map { "\(displayLabel($0.label)), \(spokenAmount($0.bb))" }
            .joined(separator: ", "))
        .accessibilityIdentifier("price-bar")
    }

    private var bar: some View {
        let total = CGFloat(segments.reduce(0) { $0 + $1.bb })
        return GeometryReader { geometry in
            if total > 0 {
                HStack(spacing: 0) {
                    ForEach(segments.filter { $0.bb > 0 }) { segment in
                        mark(segment)
                            .frame(width: geometry.size.width * CGFloat(segment.bb) / total)
                    }
                }
            }
        }
        .frame(height: 18)
        .background(GT.surface)
        .clipShape(RoundedRectangle(cornerRadius: 4))
    }

    private var key: some View {
        ForEach(segments) { segment in
            HStack(spacing: 5) {
                mark(segment)
                    .frame(width: 12, height: 12)
                Text("\(displayLabel(segment.label)) \(shownAmount(segment.bb))")
                    .font(GT.semibold(13).monospacedDigit())
                    .foregroundStyle(GT.onFelt)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func mark(_ segment: Segment) -> some View {
        Rectangle().fill(segment.fill)
            .overlay {
                if segment.hypothetical {
                    Rectangle().strokeBorder(GT.green, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                }
            }
    }

    /// Four parts fit beside each other only as bare numbers. The amounts above the bar
    /// name the unit, and `spokenAmount` always says it.
    private func shownAmount(_ value: Int) -> String {
        segments.count > 3 ? "\(value)" : amount(value)
    }

    private func amount(_ value: Int) -> String {
        if usesChips {
            return language.text("\(value)칩", value == 1 ? "1 chip" : "\(value) chips")
        }
        return "\(value) bb"
    }

    private func spokenAmount(_ value: Int) -> String {
        if usesChips { return amount(value) }
        return language.text("\(value) 빅 블라인드",
                             value == 1 ? "1 big blind" : "\(value) big blinds")
    }

    private func displayLabel(_ value: String) -> String {
        switch value {
        case "팟": language.text("팟", "Pot")
        case "벳": language.text("벳", "Bet")
        case "콜": language.text("낼 콜", "Your call")
        case "먼저 콜": language.text("먼저 콜", "Called")
        default: value
        }
    }
}
