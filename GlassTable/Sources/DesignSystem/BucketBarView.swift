// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import SwiftUI
import GlassTableEngine
import GlassTableDrills

/// A range's five buckets as one stacked bar, weakest on the left.
///
/// The bar exists because the *number* is not the lesson. "A-high boards favour the
/// opener" is only visible as a shape, and two bars stacked above each other make the
/// comparison without asking anyone to subtract two percentages in their head.
///
/// Every track uses the same 0–100% scale and category order. The values below
/// each track make the distribution readable without the colors.
struct BucketBarView: View {
    @Environment(\.learningLanguage) private var language
    @Environment(\.dynamicTypeSize) private var typeSize
    let label: String
    let distribution: RangeOnBoard
    /// Off where another percentage is the answer, so the reveal has one headline number.
    var showsHeadline = true

    /// An olive-to-felt ramp keeps the five buckets ordered in either appearance.
    private func fill(_ b: MadeHand) -> Color {
        switch b {
        case .air:      return Color.adaptive(light: 0xCDD9B2, dark: 0x586A50)
        case .draw:     return Color.adaptive(light: 0xACBF8E, dark: 0x70865F)
        case .weakPair: return Color.adaptive(light: 0x82A374, dark: 0x8BA679)
        case .topPair:  return Color.adaptive(light: 0x548362, dark: 0xABC991)
        case .strong:   return Color.adaptive(light: 0x22664D, dark: 0xD4E9AC)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            heading
            GeometryReader { geo in
                HStack(spacing: 0) {
                    ForEach(present, id: \.self) { bucket in
                        Rectangle().fill(fill(bucket))
                            .frame(width: geo.size.width * distribution.share(bucket))
                    }
                }
            }
            .frame(height: 16)
            .background(GT.surface)
            .clipShape(RoundedRectangle(cornerRadius: 4))
            if present.isEmpty {
                Text(language.text("남은 콤보 없음", "No combos left"))
                    .font(GT.body(13))
                    .foregroundStyle(GT.onFeltSecondary)
            } else if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 4) { legend }
            } else {
                FlowRow(spacing: GT.Space.compact, perRow: 3) { legend }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    private var heading: some View {
        let name = Text(label).font(GT.semibold(14)).foregroundStyle(GT.onFelt)
        // The legend's own pair buckets, so the headline matches the numbers below it.
        let share = [MadeHand.weakPair, .topPair, .strong].reduce(0) { $0 + (wholeShares[$1] ?? 0) }
        let headline = Text(language.text("페어 이상 \(share)%", "Pair or better \(share)%"))
            .font(GT.semibold(13).monospacedDigit()).foregroundStyle(GT.onFeltSecondary)
        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                name.fixedSize()
                if showsHeadline {
                    Spacer(minLength: 0)
                    headline.fixedSize()
                }
            }
            VStack(alignment: .leading, spacing: 3) {
                name
                if showsHeadline { headline }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Only the buckets the bar actually drew. A paired board makes every made pair
    /// into two pair, so 약한 페어 and 탑 페어 are *structurally* zero there — printing
    /// them anyway cost two chips and a wrapped line to say nothing.
    private var present: [MadeHand] { MadeHand.allCases.filter { distribution.share($0) > 0 } }

    /// The five buckets are one whole, so their printed values add to exactly 100 (D74).
    private var wholeShares: [MadeHand: Int] {
        let cases = MadeHand.allCases
        return Dictionary(uniqueKeysWithValues: zip(cases, WholePercent.partition(cases.map { distribution.share($0) })))
    }

    private var legend: some View {
        ForEach(present, id: \.self) { bucket in
            HStack(spacing: 4) {
                RoundedRectangle(cornerRadius: 2).fill(fill(bucket))
                    .frame(width: 9, height: 9)
                Text("\(DrillTerms.madeHand(bucket, in: language)) \(wholeShares[bucket] ?? 0)%")
                    .font(GT.body(12).monospacedDigit()).foregroundStyle(GT.onFeltSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// Keeps the zeroes the legend drops: a sighted user can see the bar has three
    /// segments, a VoiceOver user only learns a bucket is empty by being told.
    private var spoken: String {
        if present.isEmpty { return label + ", " + language.text("남은 콤보 없음", "No combos left") }
        return label + ", " + MadeHand.allCases
            .map { "\(DrillTerms.madeHand($0, in: language)) \(wholeShares[$0] ?? 0)\(language.text("퍼센트", " percent"))" }
            .joined(separator: ", ")
    }
}

/// Minimal wrapping row. `LazyVGrid` cannot do variable-width items and an `HStack`
/// clips; five bucket labels need to wrap on a 12 mini. `perRow` breaks the row at the
/// same item in both languages, whatever the length of the words.
struct FlowRow: Layout {
    var spacing: CGFloat = 8
    var perRow = Int.max

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews,
                      cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0
        for (index, s) in subviews.enumerated() {
            let size = s.sizeThatFits(.unspecified)
            if x > 0 && (x + size.width > maxWidth || index.isMultiple(of: perRow)) {
                x = 0; y += rowHeight + spacing; rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: maxWidth == .infinity ? x : maxWidth, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews,
                       cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for (index, s) in subviews.enumerated() {
            let size = s.sizeThatFits(.unspecified)
            if x > bounds.minX && (x + size.width > bounds.maxX || index.isMultiple(of: perRow)) {
                x = bounds.minX; y += rowHeight + spacing; rowHeight = 0
            }
            s.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
