// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import SwiftUI
import GlassTableEngine
import GlassTableDrills

/// The defending chart as a 13×13 grid, decisions.md §B convention: colour = action,
/// rose 3벳, honey 콜, paper 폴드. Bands come straight from `DefendChart`, so the grid
/// can never drift from what the table actually graded against.
struct DefendGridView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.learningLanguage) private var language
    @State private var showExplorer = false
    let opener: Position
    var highlight: HandClass?
    var cards: [Card] = []
    /// Keeps the hand's own verdict in view and puts the 169-cell chart one tap away.
    var folded = false

    private func action(_ h: HandClass) -> DefendAction {
        if DefendChart.threeBetRange(vsOpenFrom: opener).weight(h) > 0 { return .threeBet }
        if DefendChart.callRange(vsOpenFrom: opener).weight(h) > 0 { return .call }
        return .fold
    }

    static func bandFill(_ a: DefendAction) -> Color {
        switch a {
        case .threeBet: return Color(hex: 0xA24C39)
        case .call: return GT.actionFill
        case .fold: return GT.surface
        }
    }

    static func bandInk(_ action: DefendAction) -> Color {
        switch action {
        case .threeBet: GT.onTable
        case .call: GT.actionInk
        case .fold: GT.ink
        }
    }

    private static func bandEdge(_ action: DefendAction) -> Color {
        switch action {
        case .threeBet: GT.retryEdge
        case .call: GT.actionEdge
        case .fold: GT.border
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let highlight {
                selectedHandSummary(highlight)
                explorerButton
            }
            if folded {
                DisclosureGroup(language.text("전체 차트 보기", "See the full chart")) { chart }
                    .gtDisclosure()
                    .accessibilityIdentifier("defend-chart-detail")
            } else {
                chart
            }
        }
        .sheet(isPresented: $showExplorer) {
            DefendChartExplorer(opener: opener, ownHand: highlight)
        }
        .accessibilityElement(children: .contain)
        .overlay(alignment: .topLeading) {
            Color.clear.frame(width: 1, height: 1)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(chartAccessibilitySummary)
        }
    }

    @ViewBuilder private var chart: some View {
            // Colour never alone: the legend names each band next to its swatch.
            HStack(spacing: 12) {
                ForEach(DefendAction.allCases, id: \.self) { a in
                    HStack(spacing: 4) {
                        RoundedRectangle(cornerRadius: 2).fill(Self.bandFill(a))
                            .overlay(RoundedRectangle(cornerRadius: 2)
                                .strokeBorder(Self.bandEdge(a), lineWidth: 1))
                            .frame(width: 9, height: 9)
                        Text(DrillTerms.action(a, in: language)).font(GT.body(12)).foregroundStyle(GT.inkSecondary)
                    }
                }
            }
            if highlight != nil {
                Text(language.text("테두리로 표시한 칸이 내 패예요.", "The outlined cell is your hand."))
                    .font(GT.body(12)).foregroundStyle(GT.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            GeometryReader { geo in
                let side = (geo.size.width - 1.5 * 12) / 13
                VStack(spacing: 1.5) {
                    ForEach(RangeGrid.ranks, id: \.self) { row in
                        HStack(spacing: 1.5) {
                            ForEach(RangeGrid.ranks, id: \.self) { col in
                                cell(RangeGrid.classAt(row: row, col: col), side: side)
                            }
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(accessibilityRow(row))
                    }
                }
            }
            .aspectRatio(1, contentMode: .fit)
            // With a summary, the button sits under it instead, next to the answer.
            if highlight == nil { explorerButton }
    }

    private var explorerButton: some View {
        Button { showExplorer = true } label: {
            Label(language.text("크게 보고 패 찾기", "Enlarge and find a hand"), systemImage: "plus.magnifyingglass")
        }
        .buttonStyle(GTOutlinedAction(fills: true))
    }

    private func selectedHandSummary(_ hand: HandClass) -> some View {
        let verdict = action(hand)
        return HStack(spacing: 12) {
            if cards.count == 2 {
                HStack(spacing: 5) {
                    ForEach(cards, id: \.self) { card in PlayingCardView(card: card, size: 46) }
                }
            } else if !dynamicTypeSize.isAccessibilitySize {
                ZStack {
                    RoundedRectangle(cornerRadius: 8).fill(Self.bandFill(verdict))
                    Text(hand.description)
                        .font(GT.title(17))
                        .foregroundStyle(DefendGridView.bandInk(verdict))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .frame(width: 54, height: 44)
                .padding(.horizontal, 9)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(language.text("내 패 \(hand.description) · \(verdict.rawValue)", "Your hand \(hand.description) · \(DrillTerms.action(verdict, in: language))"))
                    .font(GT.title(15)).foregroundStyle(GT.ink)
                Text(hand.plainName(in: language))
                    .font(GT.body(13)).foregroundStyle(GT.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .gtInset(GT.Space.card, firstText: .title(17))
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(GT.surface, in: RoundedRectangle(cornerRadius: GT.Radius.control))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(language.text("내 패 \(hand.description), \(hand.plainName(in: language)), 디펜드 차트 판정 \(verdict.rawValue)", "Your hand \(hand.description), \(hand.plainName(in: language)), chart action \(DrillTerms.action(verdict, in: language))"))
        .accessibilityIdentifier("defend-selected-evidence")
    }

    private func accessibilityRow(_ row: Int) -> String {
        let cells = RangeGrid.ranks.map { col in
            let hand = RangeGrid.classAt(row: row, col: col)
            return "\(hand.description) \(DrillTerms.action(action(hand), in: language))"
        }
        let rank = String(RangeGrid.classAt(row: row, col: row).description.prefix(1))
        return language.text("\(rank) 행. ", "Row \(rank). ") + cells.joined(separator: ", ")
    }

    private var chartAccessibilitySummary: String {
        guard let highlight else {
            return language.text("\(opener.rawValue) 오픈에 맞서는 차트. 3벳, 콜, 폴드.", "Chart against an open from \(opener.rawValue). 3-bet, call, fold.")
        }
        return language.text("\(opener.rawValue) 오픈에 맞서는 차트. 내 패 \(highlight.description), \(action(highlight).rawValue).", "Chart against an open from \(opener.rawValue). Your hand \(highlight.description), \(DrillTerms.action(action(highlight), in: language)).")
    }

    private func cell(_ h: HandClass, side: CGFloat) -> some View {
        let a = action(h)
        return ZStack {
            Rectangle().fill(Self.bandFill(a))
            Text(h.description)
                .font(.system(size: max(6, side * 0.30), weight: .semibold))
                .lineLimit(1)
                .foregroundStyle(Self.bandInk(a))
        }
        .frame(width: side, height: side)
        .clipShape(RoundedRectangle(cornerRadius: max(1.5, side * 0.14)))
        .overlay {
            let isHighlighted = highlight == h
            if isHighlighted || a != .fold {
                RoundedRectangle(cornerRadius: max(1.5, side * 0.14))
                    .strokeBorder(isHighlighted ? Self.bandInk(a) : Self.bandEdge(a),
                                  lineWidth: isHighlighted ? 2 : 0.75)
            }
        }
        .accessibilityHidden(true)
    }
}

private struct DefendChartExplorer: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.learningLanguage) private var language
    @Environment(\.dynamicTypeSize) private var typeSize
    let opener: Position
    let ownHand: HandClass?
    @State private var selected: HandClass?

    private func action(_ hand: HandClass) -> DefendAction {
        if DefendChart.threeBetRange(vsOpenFrom: opener).weight(hand) > 0 { return .threeBet }
        if DefendChart.callRange(vsOpenFrom: opener).weight(hand) > 0 { return .call }
        return .fold
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                VStack(alignment: .leading, spacing: 12) {
                    Text(language.text("시작 패 차트", "Hand chart")).font(GT.title(24)).foregroundStyle(GT.ink)
                    Text(KO.wordJoined(language.text("상대가 \(opener.nameInSentence(in: language))에서 먼저 올렸을 때",
                                                     "When \(opener.nameInSentence(in: language)) raises first")))
                        .font(GT.semibold(15)).foregroundStyle(GT.ink)
                    Text(language.text("s는 같은 무늬, o는 다른 무늬예요. AA처럼 같은 글자는 페어예요. T는 10이에요.", "s means same suit; o means different suits. Repeated ranks, like AA, are pairs. T is 10."))
                        .font(GT.body(14)).foregroundStyle(GT.inkSecondary)
                    if let hand = selected ?? ownHand {
                        let verdict = action(hand)
                        let label = hand == ownHand ? language.text("내 패", "Your hand") : language.text("살펴보는 패", "Looking at")
                        Text("\(label) \(hand.description) · \(DrillTerms.action(verdict, in: language))")
                            .font(GT.title(19)).foregroundStyle(GT.ink)
                            .accessibilityIdentifier("chart-explorer-selection")
                    }
                    if let ownHand, let selected, selected != ownHand {
                        Button(language.text("내 패로 돌아가기", "Back to your hand")) {
                            self.selected = ownHand
                            proxy.scrollTo(ownHand.description, anchor: .center)
                        }.buttonStyle(GTOutlinedAction())
                    }
                    ScrollView([.horizontal, .vertical]) {
                        VStack(spacing: 4) {
                            ForEach(RangeGrid.ranks, id: \.self) { row in
                                HStack(spacing: 4) {
                                    ForEach(RangeGrid.ranks, id: \.self) { col in
                                        let hand = RangeGrid.classAt(row: row, col: col)
                                        let verdict = action(hand)
                                        let ink = DefendGridView.bandInk(verdict)
                                        let isOwn = hand == ownHand
                                        let isInspected = hand == (selected ?? ownHand)
                                        Button { selected = hand } label: {
                                            VStack(spacing: 4) {
                                                Text(hand.description).font(GT.semibold(15))
                                                Text(DrillTerms.action(verdict, in: language))
                                                    .font(GT.body(11))
                                                if isOwn {
                                                    Text(language.text("내 패", "Your hand"))
                                                        .font(GT.semibold(11))
                                                        .multilineTextAlignment(.center)
                                                        .fixedSize(horizontal: false, vertical: true)
                                                }
                                            }
                                            .frame(width: typeSize.isAccessibilitySize ? 150 : 78)
                                            .frame(minHeight: typeSize.isAccessibilitySize ? 140 : 60)
                                            .foregroundStyle(ink)
                                            .background(DefendGridView.bandFill(verdict), in: RoundedRectangle(cornerRadius: 8))
                                            .overlay {
                                                // Solid marks the cell being read; dashed keeps the
                                                // learner's own hand findable while another is inspected.
                                                if isInspected {
                                                    RoundedRectangle(cornerRadius: 8).strokeBorder(ink, lineWidth: 3)
                                                } else if isOwn {
                                                    RoundedRectangle(cornerRadius: 8)
                                                        .strokeBorder(ink, style: StrokeStyle(lineWidth: 2, dash: [5, 3]))
                                                }
                                            }
                                        }
                                        .buttonStyle(.plain)
                                        .gtTablePartTextCap()
                                        .id(hand.description)
                                        .accessibilityIdentifier("chart-cell-\(hand.description)")
                                        .accessibilityLabel((isOwn ? language.text("내 패, ", "Your hand, ") : "")
                                                            + "\(hand.description), \(DrillTerms.action(verdict, in: language))")
                                        .accessibilityAddTraits(isInspected ? .isSelected : [])
                                    }
                                }
                            }
                        }.padding(4)
                    }
                    // The chart scrolls sideways too; the sheet itself covers up and down.
                    .scrollsWithoutPressing(.horizontal)
                    .onAppear {
                        // iOS 18 ignores a scroll requested before the sheet's first layout,
                        // leaving the learner's hand off screen at large text sizes.
                        DispatchQueue.main.async {
                            if let ownHand { proxy.scrollTo(ownHand.description, anchor: .center) }
                        }
                    }
                }
                .gtContentEdge()
            }
            .background(FeltBackground())
            .gtChrome(leading: { ChromeButton.close { dismiss() } })
            .gtSheetSurface()
        }
    }
}
