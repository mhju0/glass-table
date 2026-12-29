// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import SwiftUI
import GlassTableDrills
import GlassTableEngine

/// "What if this hand ran again?" (D84). The revealed hands stay on the felt, the shared
/// cards still to come are dealt again, and every deal becomes one small card: filled for a
/// win, half filled for a tie, hollow for a loss. It saves nothing and grades nothing.
struct HandRerunView: View {
    @Environment(\.learningLanguage) private var language
    @Environment(\.dynamicTypeSize) private var textSize
    let spot: HandRerunSpot
    let onClose: () -> Void
    @State private var street: PracticeStreet
    @State private var reruns: [PracticeStreet: HandRerun] = [:]
    /// The first deal waits for the sheet to finish rising. Later ones answer the tap at once.
    @State private var hasSwitched = false
    // The marks sit in a line of text, so they grow with it.
    @ScaledMetric(relativeTo: .body) private var ownMark: CGFloat = 14
    @ScaledMetric(relativeTo: .body) private var legendMark: CGFloat = 13

    private static let cardSize: CGFloat = 40

    init(spot: HandRerunSpot, table: PracticeTableState, onClose: @escaping () -> Void) {
        self.spot = spot
        self.onClose = onClose
        var opening = HandRerunSpot.openingStreet(for: table)
        #if DEBUG
        if let demo = ProcessInfo.processInfo.environment["GT_DEMO_RERUN_STREET"].flatMap(PracticeStreet.init(rawValue:)) {
            opening = demo
        }
        #endif
        _street = State(initialValue: opening)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(language.text("보드 다시 깔아 보기", "Run it again"))
                    .font(GT.title(26)).foregroundStyle(GT.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("rerun-title")
                GTSegments(items: HandRerun.streets, selection: street, title: startTitle,
                           identifier: { "rerun-street-\($0.rawValue)" }, onSelect: start)
                answer
                table
                Text(note)
                    .font(GT.body(14)).foregroundStyle(GT.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("rerun-note")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .gtContentEdge()
        }
        .accessibilityIdentifier("rerun-content")
        .background(FeltBackground())
        .gtChrome(leading: { ChromeButton.close(onClose).accessibilityIdentifier("rerun-close") })
        .gtSheetSurface()
        .task { await count() }
        // Read after the control's own "selected", which would cut it off. The id is the street
        // whose result is on screen, so choosing another street cancels this one.
        .task(id: reruns[street]?.street) {
            guard hasSwitched, let rerun = reruns[street],
                  (try? await Task.sleep(for: .milliseconds(700))) != nil else { return }
            AccessibilityNotification.Announcement(
                "\(rerun.headline(in: language)) \(rerun.placement(in: language))").post()
        }
    }

    // MARK: Choosing where to start

    private func startTitle(_ street: PracticeStreet) -> String {
        switch street {
        case .preflop: language.text("프리플랍부터", "From preflop")
        case .flop: language.text("플랍부터", "From the flop")
        default: language.text("턴부터", "From the turn")
        }
    }

    private func start(from next: PracticeStreet) {
        guard next != street else { return }
        hasSwitched = true
        street = next
    }

    /// Up to 3,000 deals, counted off the main actor. The street on screen comes first.
    private func count() async {
        let spot = spot
        for street in [street] + HandRerun.streets.filter({ $0 != street }) where reruns[street] == nil {
            let worker = Task.detached(priority: .userInitiated) {
                spot.rerun(from: street, isCancelled: { Task.isCancelled })
            }
            let counted = await withTaskCancellationHandler(operation: { await worker.value },
                                                            onCancel: { worker.cancel() })
            guard !Task.isCancelled, let counted else { return }
            reruns[street] = counted
        }
    }

    // MARK: The answer

    private var answer: some View {
        let rerun = reruns[street]
        return VStack(alignment: .leading, spacing: 4) {
            Text(rerun?.headline(in: language) ?? " ")
                .font(GT.title(GT.Typography.resultSize))
                .accessibilityIdentifier("rerun-headline")
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                // The mark ties this line to the one gold card on the felt.
                if let rerun { HandRerunMark(outcome: rerun.actual, height: ownMark, isPlayed: true, onPaper: true) }
                Text(rerun?.placement(in: language) ?? " ")
                    .font(GT.semibold(16))
                    .accessibilityIdentifier("rerun-placement")
            }
        }
        .foregroundStyle(GT.ink)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var note: String {
        let basis = language.text("마지막에 공개된 패로, 아무도 폴드하지 않는 걸로 셌어요. 선택할 때는 몰랐던 패라서 내 선택의 점수는 아니에요.",
                                  "Counted from the hands shown at the end, with no folds. You couldn't see them, so this isn't a grade.")
        guard spot.hasFoldedHand else { return basis }
        return basis + " " + language.text("폴드한 사람의 카드는 모르는 카드로 셌어요.", "Folded cards count as unknown.")
    }

    // MARK: The felt

    private var table: some View {
        let hands = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(alignment: .top, spacing: GT.Space.related))
        return VStack(alignment: .leading, spacing: 14) {
            hands {
                cards(language.text("내 카드", "Your cards"), spot.hero)
                ForEach(spot.opponents, id: \.seat) { opponent in
                    cards(FreeTableWords.seatName(opponent.seat, language: language), opponent.cards)
                }
            }
            board
            results
        }
        .foregroundStyle(GT.onTable)
        .padding(GT.Space.card)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { TableFeltSurface() }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("rerun-table")
    }

    private func cards(_ title: String, _ cards: [Card]) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            label(title)
            HStack(spacing: 4) {
                // Higher card first, as the table and the hand review show the same two cards.
                ForEach(cards.sorted(by: BeatScript.byRank), id: \.self) { PlayingCardView(card: $0, size: Self.cardSize) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
    }

    /// The shared cards that stay, then an empty place for each one that is dealt again.
    private var board: some View {
        let kept = spot.keptBoard(from: street)
        return VStack(alignment: .leading, spacing: 5) {
            label(language.text("공용 카드", "Shared cards"))
            HStack(spacing: 4) {
                ForEach(0..<5, id: \.self) { index in
                    if kept.indices.contains(index) {
                        PlayingCardView(card: kept[index], size: Self.cardSize)
                    } else {
                        EmptyCardPlace(size: Self.cardSize)
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(language.text("공용 카드", "Shared cards"))
        .accessibilityValue(kept.isEmpty ? language.text("다섯 장 모두 새로 깔아요", "All five are dealt again")
            : kept.map { $0.spoken(in: language) }.joined(separator: ", "))
        .accessibilityIdentifier("rerun-board")
    }

    @ViewBuilder private var results: some View {
        let rerun = reruns[street]
        VStack(alignment: .leading, spacing: GT.Space.compact) {
            label(rerun?.basis(in: language) ?? " ").accessibilityIdentifier("rerun-basis")
            // One fixed shape for every street, so nothing below it moves.
            Color.clear
                .aspectRatio(HandRerunField.aspect, contentMode: .fit)
                .overlay {
                    if let rerun {
                        Group {
                            if rerun.rivers.isEmpty {
                                HandRerunDeal(rerun: rerun, delay: hasSwitched ? 0 : 0.35)
                            } else {
                                HandRerunRivers(rerun: rerun)
                            }
                        }
                        .id(street)
                    }
                }
            legend(rerun)
        }
    }

    private func label(_ text: String) -> some View {
        Text(text).font(GT.semibold(13)).foregroundStyle(GT.onTableSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func legend(_ rerun: HandRerun?) -> some View {
        FlowRow(spacing: 14) {
            ForEach(HandRerun.Outcome.allCases, id: \.self) { outcome in
                HStack(spacing: 6) {
                    HandRerunMark(outcome: outcome, height: legendMark)
                    Text(name(outcome)).font(GT.body(15))
                    Text(rerun.map { HandRerun.grouped($0.count(outcome)) } ?? " ")
                        .font(GT.semibold(15).monospacedDigit())
                }
                .fixedSize()
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(rerun.map { rerun in
            HandRerun.Outcome.allCases.map { "\(name($0)) \(HandRerun.grouped(rerun.count($0)))" }.joined(separator: ", ")
        } ?? "")
        .accessibilityIdentifier("rerun-legend")
    }

    private func name(_ outcome: HandRerun.Outcome) -> String {
        switch outcome {
        case .win: language.text("이겨요", "Win")
        case .split: language.text("무승부", "Tie")
        case .loss: language.text("져요", "Lose")
        }
    }
}

/// One deal as a small card. The fill carries the result, so it reads without colour. The
/// hand that was really played is gold.
struct HandRerunMark: View {
    let outcome: HandRerun.Outcome
    let height: CGFloat
    var isPlayed = false
    var onPaper = false

    /// Gold on light paper needs a dark edge. On dark paper the gold itself is the edge, as on
    /// the felt.
    private static let paperEdge = Color.adaptive(light: 0x846137, dark: 0xFFC86D)

    var body: some View {
        let ink = isPlayed ? GT.actionFill : GT.cardFace
        let edge = onPaper ? Self.paperEdge : ink.opacity(isPlayed || outcome != .loss ? 1 : HandRerunField.hollowOpacity)
        let shape = RoundedRectangle(cornerRadius: height * 0.16)
        shape.fill(outcome == .win ? ink : .clear)
            .overlay(alignment: .bottom) {
                if outcome == .split { ink.frame(height: height * 0.52) }
            }
            .clipShape(shape)
            .overlay { shape.strokeBorder(edge, lineWidth: max(1.2, height * 0.11)) }
            .frame(width: height * 0.72, height: height)
            .accessibilityHidden(true)
    }
}

/// Plays one deal: the results land in the order they were dealt, then gather by result.
private struct HandRerunDeal: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let rerun: HandRerun
    let delay: Double
    @State private var progress = 0.0

    var body: some View {
        HandRerunField(rerun: rerun, progress: reduceMotion ? 1 : progress)
            .onAppear {
                withAnimation(GT.Motion.rerunDeal.delay(delay)) { progress = 1 }
            }
    }
}

/// Up to 1,000 small cards in columns of twenty. Gathered, each group's width is its share
/// of the deals. Drawn in one pass, because a thousand views would not keep up.
private struct HandRerunField: View, Animatable {
    static let columns = 50, rows = 20
    /// Fifty by twenty playing-card shapes with room between them.
    static let aspect: CGFloat = 1.95
    /// Keeps a hollow card's edge above 3:1 on the lightest felt.
    static let hollowOpacity = 0.7
    /// The share of the motion in which the cards land. They gather in the rest.
    private static let landing = 0.55

    let outcomes: [HandRerun.Outcome]
    let slots: [Int]
    let played: Int
    var progress: Double

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    init(rerun: HandRerun, progress: Double) {
        outcomes = rerun.outcomes
        slots = rerun.gatheredSlots
        played = rerun.actualIndex
        self.progress = progress
    }

    var body: some View {
        Canvas { context, size in
            let cell = CGSize(width: size.width / CGFloat(Self.columns), height: size.height / CGFloat(Self.rows))
            let mark = CGSize(width: cell.width * 0.74, height: cell.height * 0.8)
            let line = max(0.7, mark.width * 0.19)
            let landed = Int((Double(outcomes.count) * min(1, progress / Self.landing)).rounded(.up))
            let gather = Self.eased(max(0, (progress - Self.landing) / (1 - Self.landing)))

            func frame(_ deal: Int, _ size: CGSize) -> CGRect {
                let from = Self.center(deal, cell), to = Self.center(slots[deal], cell)
                return CGRect(x: from.x + (to.x - from.x) * gather - size.width / 2,
                              y: from.y + (to.y - from.y) * gather - size.height / 2,
                              width: size.width, height: size.height)
            }
            func outline(_ rect: CGRect, _ line: CGFloat) -> Path {
                Path(roundedRect: rect.insetBy(dx: line / 2, dy: line / 2), cornerRadius: rect.height * 0.14)
            }

            // Every face is filled on its own. One path holding hundreds of them left stray
            // pixels between the cards.
            let face = context.resolve(.color(GT.cardFace))
            var edges = Path(), hollow = Path()
            for deal in 0..<landed where deal != played {
                let rect = frame(deal, mark)
                switch outcomes[deal] {
                case .win: context.fill(Path(roundedRect: rect, cornerRadius: 1), with: face)
                case .split:
                    let half = CGRect(x: rect.minX, y: rect.midY, width: rect.width, height: rect.height / 2)
                    context.fill(Path(half), with: face)
                    edges.addPath(outline(rect, line))
                case .loss: hollow.addPath(outline(rect, line))
                }
            }
            context.stroke(hollow, with: .color(GT.cardFace.opacity(Self.hollowOpacity)), lineWidth: line)
            context.stroke(edges, with: face, lineWidth: line)

            guard played < landed else { return }
            // The played hand clears a little felt around itself, so it shows inside its group.
            let clearing = frame(played, CGSize(width: cell.width * 1.5, height: cell.height * 1.4))
            context.blendMode = .clear
            context.fill(Path(roundedRect: clearing, cornerRadius: 2), with: .color(.black))
            context.blendMode = .normal
            let own = frame(played, CGSize(width: cell.width * 1.12, height: cell.height * 1.08))
            let ownLine = line * 1.5
            switch outcomes[played] {
            case .win: context.fill(Path(roundedRect: own, cornerRadius: 1.4), with: .color(GT.actionFill))
            case .split:
                context.fill(Path(CGRect(x: own.minX, y: own.midY, width: own.width, height: own.height / 2)),
                             with: .color(GT.actionFill))
                context.stroke(outline(own, ownLine), with: .color(GT.actionFill), lineWidth: ownLine)
            case .loss: context.stroke(outline(own, ownLine), with: .color(GT.actionFill), lineWidth: ownLine)
            }
        }
        .accessibilityHidden(true)
    }

    private static func center(_ slot: Int, _ cell: CGSize) -> CGPoint {
        CGPoint(x: (CGFloat(slot / rows) + 0.5) * cell.width, y: (CGFloat(slot % rows) + 0.5) * cell.height)
    }

    private static func eased(_ t: Double) -> CGFloat {
        let t = min(1, t)
        return t < 0.5 ? 4 * t * t * t : 1 - pow(-2 * t + 2, 3) / 2
    }
}

/// Every river the deck still holds, a row for each suit from ace down to two. A card already
/// on the table leaves its place empty.
private struct HandRerunRivers: View {
    @Environment(\.learningLanguage) private var language
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let rerun: HandRerun
    @State private var shown = false

    private static let gap: CGFloat = 3
    private static let suits = [3, 2, 1, 0]
    private static let ranks = Array(stride(from: 14, through: 2, by: -1))

    var body: some View {
        let results = Dictionary(uniqueKeysWithValues: zip(rerun.rivers, rerun.outcomes))
        let played = rerun.rivers[rerun.actualIndex]
        GeometryReader { proxy in
            let columns = CGFloat(Self.ranks.count)
            let size = (proxy.size.width - Self.gap * (columns - 1)) / columns / 0.72
            let rows = CGFloat(Self.suits.count)
            VStack(spacing: max(4, (proxy.size.height - size * rows) / (rows - 1))) {
                ForEach(Self.suits, id: \.self) { suit in
                    HStack(spacing: Self.gap) {
                        ForEach(Self.ranks, id: \.self) { rank in
                            let card = Card(rank: rank, suit: suit)
                            if let outcome = results[card] {
                                RiverCard(card: card, outcome: outcome, size: size, isPlayed: card == played)
                            } else {
                                Color.clear.frame(width: size * 0.72, height: size)
                            }
                        }
                    }
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .opacity(shown || reduceMotion ? 1 : 0)
        .onAppear { withAnimation(GT.Motion.fade) { shown = true } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityIdentifier("rerun-rivers")
    }

    /// Names the rivers of every result but the most common one, which is all the others.
    private var spoken: String {
        let common = HandRerun.Outcome.allCases.max { rerun.count($0) < rerun.count($1) }
        let groups = HandRerun.Outcome.allCases.filter { $0 != common && rerun.count($0) > 0 }
        guard !groups.isEmpty else { return rerun.headline(in: language) }
        return groups.map { outcome in
            let title = switch outcome {
            case .win: language.text("이기는 리버", "Rivers that win")
            case .split: language.text("무승부가 되는 리버", "Rivers that tie")
            case .loss: language.text("지는 리버", "Rivers that lose")
            }
            let cards = zip(rerun.rivers, rerun.outcomes).filter { $1 == outcome }.map { $0.0.spoken(in: language) }
            return "\(title): \(cards.joined(separator: ", "))"
        }.joined(separator: ". ")
    }
}

/// A river as a mini card: a face for a win, only its outline for a loss, half of each for a tie.
private struct RiverCard: View {
    let card: Card
    let outcome: HandRerun.Outcome
    let size: CGFloat
    let isPlayed: Bool

    private var stock: PlayingCardView.Stock {
        switch outcome {
        case .win: .whole
        case .split: .lowerHalf
        case .loss: .edge
        }
    }

    var body: some View {
        PlayingCardView(card: card, size: size, stock: stock)
        .overlay {
            if isPlayed {
                RoundedRectangle(cornerRadius: PlayingCardView.cornerRadius(for: size) + 2)
                    .strokeBorder(GT.actionFill, lineWidth: 2)
                    .padding(-2.5)
            }
        }
        .zIndex(isPlayed ? 1 : 0)
    }
}
