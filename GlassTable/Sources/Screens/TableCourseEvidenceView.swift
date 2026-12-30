// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import SwiftUI
import GlassTableEngine
import GlassTableDrills

struct TableCourseEvidenceView: View {
    @Environment(\.learningLanguage) private var language
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.tableFelt) private var tableFelt
    static let chartAnchor = "table-course-chart-top"
    let evidence: TableCourseEvidence

    private var hasTable: Bool {
        !evidence.seats.isEmpty || !evidence.cards.isEmpty || !evidence.opponent.isEmpty
            || !evidence.board.isEmpty || !evidence.comparisonBoard.isEmpty
    }

    private var hasNotes: Bool {
        evidence.chart != nil || !evidence.distributions.isEmpty || (!hasTable && !evidence.rows.isEmpty)
    }

    var body: some View {
        if hasTable || hasNotes {
            VStack(alignment: .leading, spacing: GT.Space.related) {
                if hasTable { table.gtFeltPanel() }
                // Charts and text stay on paper (D86).
                if hasNotes {
                    VStack(alignment: .leading, spacing: GT.Space.related) {
                        if !hasTable { facts(label: GT.ink, value: GT.inkSecondary) }
                        if let chart = evidence.chart { chartGrid(chart) }
                        distributions
                    }
                    .padding(GT.Space.card)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .gtCard()
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("table-course-evidence")
        }
    }

    private var table: some View {
        VStack(alignment: .leading, spacing: GT.Space.related) {
            if !evidence.seats.isEmpty { diagram(evidence.seats) }
            if !evidence.cards.isEmpty { cards(evidence.cards.highCardFirst, title: language.text("내 카드", "Your cards")) }
            if !evidence.opponent.isEmpty {
                cards(evidence.opponent.highCardFirst, title: language.text("상대 카드", "Opponent's cards"))
            }
            if !evidence.board.isEmpty {
                cards(evidence.board, title: evidence.comparisonBoard.isEmpty
                      ? language.text("공용 카드", "Shared cards") : language.text("보드 A", "Board A"))
            }
            if !evidence.comparisonBoard.isEmpty {
                cards(evidence.comparisonBoard, title: language.text("보드 B", "Board B"))
            }
            facts(label: GT.onTable, value: GT.onTableSecondary)
        }
    }

    private func facts(label: Color, value: Color) -> some View {
        ForEach(Array(evidence.rows.enumerated()), id: \.offset) { _, row in
            VStack(alignment: .leading, spacing: GT.Space.compact) {
                Text(row.label.text(in: language)).font(GT.semibold(14)).foregroundStyle(label)
                Text(row.value.text(in: language)).font(GT.body(14)).foregroundStyle(value)
            }
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
        }
    }

    @ViewBuilder private func diagram(_ seats: [TableCourseSeat]) -> some View {
        Text(language.text("시계 방향", "Clockwise order"))
            .font(GT.semibold(14)).foregroundStyle(GT.onTable)
        if textSize > .large {
            VStack(alignment: .leading, spacing: GT.Space.compact) {
                ForEach(Array(seats.enumerated()), id: \.offset) { offset, seat in
                    seatTile(seat, offset: offset).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        } else {
            GeometryReader { proxy in
                let tileWidth = min(94, proxy.size.width * 0.33)
                ZStack {
                    Ellipse().strokeBorder(GT.tableHairline, lineWidth: 1)
                        .frame(width: proxy.size.width - tileWidth, height: proxy.size.height - 48)
                        .accessibilityHidden(true)
                    ForEach(Array(seats.enumerated()), id: \.offset) { offset, seat in
                        seatTile(seat, offset: offset)
                            .frame(width: tileWidth)
                            .position(Self.seatCenter(offset, of: seats.count, in: proxy.size, tileWidth: tileWidth))
                    }
                }
            }
            .frame(height: seats.count > 4 ? 278 : 222)
        }
    }

    /// The first seat stands at the top of the ellipse and the others follow clockwise.
    /// Typed steps outside the view builder: Xcode 26.3 gives up on this arithmetic inside it.
    private static func seatCenter(_ index: Int, of count: Int, in size: CGSize, tileWidth: CGFloat) -> CGPoint {
        let turn = 2 * CGFloat.pi * CGFloat(index) / CGFloat(count)
        let angle = -CGFloat.pi / 2 + turn
        let across = (size.width - tileWidth) / 2
        let down = (size.height - 66) / 2
        let x = size.width / 2 + across * cos(angle)
        let y = size.height / 2 + down * sin(angle)
        return CGPoint(x: x, y: y)
    }

    private func seatTile(_ seat: TableCourseSeat, offset: Int) -> some View {
        let shape = RoundedRectangle(cornerRadius: GT.Radius.control)
        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                if seat.highlighted {
                    Image(systemName: "scope").font(GT.semibold(11))
                        .foregroundStyle(GT.onTable).accessibilityHidden(true)
                }
                Text(seat.label.text(in: language)).font(GT.semibold(13)).foregroundStyle(GT.onTable)
            }
            if let detail = seat.detail { Text(detail.text(in: language)).font(GT.body(12)) }
            if let chips = seat.chips {
                Text(language.text("\(chips)칩", chips == 1 ? "1 chip" : "\(chips) chips"))
                    .font(GT.body(12).monospacedDigit())
            }
            if seat.folded { Text(language.text("폴드", "Folded")).font(GT.body(12)) }
        }
        .foregroundStyle(GT.onTableSecondary)
        .fixedSize(horizontal: false, vertical: true)
        .padding(7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tableFelt.deepColor, in: shape)
        .overlay(shape.strokeBorder(seat.highlighted ? GT.actionFill : tableFelt.seatLineColor,
                                    lineWidth: seat.highlighted ? 2 : 1))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(seat.highlighted ? .isSelected : [])
        .accessibilitySortPriority(Double(-offset))
        .accessibilityIdentifier("table-course-seat-\(offset)")
    }

    private func cards(_ cards: [Card], title: String) -> some View {
        VStack(alignment: .leading, spacing: GT.Space.compact) {
            Text(title).font(GT.semibold(14)).foregroundStyle(GT.onTable)
            HStack(spacing: GT.Space.compact) {
                ForEach(cards, id: \.self) { PlayingCardView(card: $0, size: 44) }
            }
        }
    }

    private var distributions: some View {
        ForEach(Array(evidence.distributions.enumerated()), id: \.offset) { _, distribution in
            distributionPanel(distribution)
        }
    }

    private func distributionPanel(_ distribution: TableCourseDistribution) -> some View {
        VStack(alignment: .leading, spacing: GT.Space.related) {
            Text(distribution.title.text(in: language))
                .font(GT.semibold(16)).foregroundStyle(GT.ink).accessibilityAddTraits(.isHeader)
                .fixedSize(horizontal: false, vertical: true)
            let raw = distribution.bands.map(\.share)
            // Parts of one whole add to exactly 100; independent shares round on their own (D74).
            let shares = abs(raw.reduce(0, +) - 1) < 0.001
                ? WholePercent.partition(raw).map(String.init)
                : raw.map { WholePercent.text($0 * 100) }
            ForEach(Array(distribution.bands.enumerated()), id: \.offset) { index, band in
                let label = band.label.text(in: language)
                let share = "\(shares[index])%"
                VStack(alignment: .leading, spacing: GT.Space.compact) {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: GT.Space.related) {
                            Text(label).fixedSize()
                            Spacer(minLength: 0)
                            Text(share).monospacedDigit().fixedSize()
                        }
                        VStack(alignment: .leading, spacing: GT.Space.compact) {
                            Text(label)
                            Text(share).monospacedDigit()
                        }
                    }
                    .font(GT.body(14))
                    .foregroundStyle(GT.ink)
                    GeometryReader { geometry in
                        Capsule().fill(GT.progressTrack)
                            .overlay(alignment: .leading) {
                                Capsule().fill(GT.green)
                                    .frame(width: geometry.size.width * band.share)
                            }
                    }
                    .frame(height: 7)
                    .accessibilityHidden(true)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(label)
                .accessibilityValue(share)
            }
        }
        .padding(.top, GT.Space.compact)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("table-course-distribution")
    }

    private func chartGrid(_ chart: TableCourseChart) -> some View {
        let focusRow = chart.rows.first { $0.contains(where: \.highlighted) }
        let highlighted = focusRow?.first(where: \.highlighted)
        return VStack(alignment: .leading, spacing: GT.Space.compact) {
            Text(chart.title.text(in: language)).font(GT.semibold(15)).foregroundStyle(GT.ink)
                .fixedSize(horizontal: false, vertical: true)
                .id(Self.chartAnchor)
            if let focusRow, let index = focusRow.firstIndex(where: \.highlighted) {
                let start = max(1, min(index - 1, focusRow.count - 3))
                Label(language.text("표시된 칸", "Highlighted cell"), systemImage: "scope")
                    .font(GT.semibold(14)).foregroundStyle(GT.ink)
                HStack(spacing: 2) {
                    ForEach(focusRow.dropFirst(start).prefix(3), id: \.label) { cell in
                        chartCell(cell, chart: chart, isHeader: false)
                            .accessibilityIdentifier(cell.highlighted ? "table-course-highlighted-cell" : cell.label)
                    }
                }
                .gtTablePartTextCap()
            }
            Text(language.text("차트를 옆으로 밀어 보세요.", "Swipe sideways for more."))
                .font(GT.body(13)).foregroundStyle(GT.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
            ScrollViewReader { proxy in
                ScrollView(.horizontal) {
                    VStack(spacing: 2) {
                        ForEach(Array(chart.rows.enumerated()), id: \.offset) { rowIndex, row in
                            HStack(spacing: 2) {
                                ForEach(Array(row.enumerated()), id: \.offset) { columnIndex, cell in
                                    let isHeader = rowIndex == 0 || columnIndex == 0
                                    chartCell(cell, chart: chart, isHeader: isHeader)
                                        .id(isHeader ? "header-\(rowIndex)-\(columnIndex)" : cell.label)
                                }
                            }
                        }
                    }
                    .gtTablePartTextCap()
                }
                .task(id: highlighted?.label) {
                    if let highlighted {
                        await Task.yield()
                        proxy.scrollTo(highlighted.label, anchor: .center)
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("table-course-chart")
            }
        }
    }

    private func chartCell(_ cell: TableCourseChartCell, chart: TableCourseChart, isHeader: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 3)
        let fill = isHeader ? GT.tableFeltDeep : cell.active ? GT.actionFill : cell.secondary ? GT.supportFill : GT.surface
        let ink = isHeader ? GT.onTable : cell.active ? GT.actionInk : cell.secondary ? GT.supportInk : GT.ink
        let action = cell.active ? chart.activeLabel : cell.secondary ? chart.secondaryLabel : chart.inactiveLabel
        return Text(cell.label)
            .font(GT.semibold(11).monospaced()).foregroundStyle(ink).lineLimit(1).fixedSize()
            .frame(minWidth: textSize.isAccessibilitySize ? 56 : 31, minHeight: textSize.isAccessibilitySize ? 36 : 24)
            .background(fill, in: shape)
            .overlay(alignment: .topTrailing) {
                if cell.active || cell.secondary {
                    Image(systemName: cell.active ? "plus" : "circle.fill")
                        .font(GT.fixed(5).bold())
                        .foregroundStyle(ink)
                        .padding(2)
                        .accessibilityHidden(true)
                }
            }
            .overlay {
                if cell.highlighted {
                    shape.strokeBorder(ink, lineWidth: 2)
                }
            }
            .accessibilityHidden(isHeader)
            .accessibilityValue(action?.text(in: language) ?? "")
            .accessibilityAddTraits(cell.highlighted ? .isSelected : [])
    }
}
