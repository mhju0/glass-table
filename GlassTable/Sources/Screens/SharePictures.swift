// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import SwiftUI
import GlassTableEngine
import GlassTableDrills

/// The table every shared picture is laid on: felt, rail and one stitched line, running to
/// the edges so no corner turns black in a chat. Always the default green with fixed text
/// sizes, so a picture looks the same whatever the phone's settings (D89).
struct ShareTable<Content: View>: View {
    static var width: CGFloat { 360 }
    let language: LearningLanguage
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 7) {
                Image(systemName: "suit.spade.fill").font(.system(size: 15))
                Text("Glass Table").font(GT.title(17))
                Spacer(minLength: 12)
                Text(language.text("홀덤 배우기", "Learn Hold'em"))
                    .font(GT.semibold(14)).foregroundStyle(GT.onTableSecondary)
            }
            .foregroundStyle(GT.onTable)
            content
        }
        .padding(28)
        .frame(width: Self.width, alignment: .leading)
        .background {
            TableFelt.green.gradient()
                .overlay(Rectangle().strokeBorder(TableFelt.green.railColor, lineWidth: 5))
                .overlay {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(GT.onTable.opacity(0.20), lineWidth: 1).padding(11)
                }
        }
        .environment(\.dynamicTypeSize, .large)
        .environment(\.colorScheme, .light)
        .environment(\.tableFelt, .green)
        .environment(\.learningLanguage, language)
    }
}

@MainActor
enum SharePicture {
    static func render(_ picture: some View) -> UIImage? {
        let renderer = ImageRenderer(content: picture)
        renderer.scale = 3
        return renderer.uiImage
    }
}

/// What a learner can share after a milestone: what they learned and how far along the path
/// it is, never chips, scores or money. Each unit of the path is one card, ace to ace,
/// turned over once the unit is finished.
struct MilestoneCardView: View {
    let milestone: LearningMilestone
    /// Nil when a finished unit is opened again: the day it ended is not kept.
    let date: Date?
    /// One flag for each unit of the path. Empty for a milestone outside it.
    var path: [Bool] = []
    let language: LearningLanguage

    var body: some View {
        ShareTable(language: language) {
            Text(milestone.kind(in: language))
                .font(GT.semibold(16)).foregroundStyle(GT.tableAccent)
                .padding(.top, 22)
            Text(KO.wordJoined(milestone.title(in: language)))
                .font(GT.title(26)).foregroundStyle(GT.onTable)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 4)
            if !path.isEmpty { pathCards.padding(.top, 20) }
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(milestone.detail(in: language))
                Spacer(minLength: 0)
                if let date {
                    Text(date.formatted(.dateTime.year().month().day()
                        .locale(Locale(identifier: language == .korean ? "ko_KR" : "en_US"))))
                }
            }
            .font(GT.body(14)).foregroundStyle(GT.onTableSecondary)
            .padding(.top, 20)
        }
    }

    private var pathCards: some View {
        let latest = if case let .unitFinished(unit) = milestone { unit.pathNumber } else { Int?.none }
        return LazyVGrid(columns: Array(repeating: GridItem(.fixed(36), spacing: 8.6), count: 7), spacing: 9) {
            ForEach(1...path.count, id: \.self) { number in
                PlayingCardView(card: Self.card(forUnit: number), size: 50, faceDown: !path[number - 1])
                    .overlay {
                        if number == latest {
                            RoundedRectangle(cornerRadius: PlayingCardView.cornerRadius(for: 50) + 2)
                                .strokeBorder(GT.actionFill, lineWidth: 2.5).padding(-2.5)
                        }
                    }
            }
        }
    }

    /// The path has 14 units, and a run of cards from ace up to ace has 14 cards.
    static func card(forUnit number: Int) -> Card {
        Card(rank: number == 1 ? 14 : number, suit: [3, 2, 0, 1][(number - 1) % 4])
    }
}

/// Today's hand as a question for a friend. It never shows the answer.
struct DailyHandCardView: View {
    let spot: CallFoldSpot
    let dateText: String
    let language: LearningLanguage

    var body: some View {
        ShareTable(language: language) {
            Text(language.text("오늘의 한 판 · \(dateText)", "Today's hand · \(dateText)"))
                .font(GT.semibold(16)).foregroundStyle(GT.tableAccent)
                .padding(.top, 22)
            Text(language.text("콜할까요, 폴드할까요?", "Call or fold?"))
                .font(GT.title(26)).foregroundStyle(GT.onTable)
                .padding(.top, 4)
            HStack(alignment: .top, spacing: 0) {
                region(language.text("내 카드", "Your cards"), spot.hero.sorted(by: BeatScript.byRank))
                region(language.text("상대 카드", "Opponent's cards"), spot.villain.sorted(by: BeatScript.byRank))
            }
            .padding(.top, 20)
            region(language.text("공용 카드", "Shared cards"), spot.board).padding(.top, 16)
            Text(language.text("팟 \(spot.pot)칩 · 상대 벳 \(spot.bet)칩",
                               "Pot \(spot.pot) chips · Opponent bets \(spot.bet)"))
                .font(GT.semibold(17)).foregroundStyle(GT.onTable)
                .frame(maxWidth: .infinity)
                .padding(.top, 18)
        }
    }

    private func region(_ title: String, _ cards: [Card]) -> some View {
        VStack(spacing: 7) {
            Text(title).font(GT.semibold(13)).foregroundStyle(GT.onTableSecondary)
            HStack(spacing: 6) {
                ForEach(Array(cards.enumerated()), id: \.offset) { PlayingCardView(card: $0.element, size: 62) }
            }
        }
        .frame(maxWidth: .infinity)
    }
}

/// The milestone's picture with a share button under it, for a finish page.
struct MilestoneShareSection: View {
    @Environment(ProgressionModel.self) private var model
    @Environment(\.learningLanguage) private var language
    let milestone: LearningMilestone
    let date: Date?
    @State private var image: UIImage?

    /// What the picture is drawn from. The page learns the finish date a moment after it
    /// appears, so a new date draws the picture again.
    private struct Drawing: Equatable {
        let language: LearningLanguage
        let date: Date?
    }

    private var path: [Bool] {
        guard case .unitFinished = milestone else { return [] }
        return LearnPath(state: model.state).units.map { $0.doneCount == $0.cards.count }
    }

    private var spoken: String {
        let done = path.filter { $0 }.count
        let progress = path.isEmpty ? "" : language.text(". 전체 \(path.count)단원 중 \(done)단원을 마쳤어요",
                                                         ". \(done) of \(path.count) units finished")
        return "\(milestone.kind(in: language)): \(milestone.title(in: language))\(progress)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: GT.Space.compact) {
            if let image {
                Image(uiImage: image).resizable().scaledToFit()
                    .frame(maxWidth: ShareTable<EmptyView>.width)
                    .clipShape(RoundedRectangle(cornerRadius: GT.Radius.panel, style: .continuous))
                    .frame(maxWidth: .infinity)
                    .accessibilityLabel(spoken)
                ShareLink(item: Image(uiImage: image),
                          message: Text(language.text("Glass Table로 홀덤을 배우고 있어요. \(StoreLink.app.absoluteString)",
                                                      "I'm learning Hold'em with Glass Table. \(StoreLink.app.absoluteString)")),
                          preview: SharePreview(milestone.title(in: language), image: Image(uiImage: image))) {
                    Label(language.text("공유하기", "Share"), systemImage: "square.and.arrow.up")
                }
                .buttonStyle(GTOutlinedAction(fills: true))
                .accessibilityIdentifier("milestone-share")
            }
        }
        // Drawn before the page first shows, so nothing below the picture moves.
        .onAppear(perform: draw)
        .onChange(of: Drawing(language: language, date: date)) { draw() }
    }

    private func draw() {
        image = SharePicture.render(MilestoneCardView(milestone: milestone, date: date, path: path, language: language))
    }
}

/// Sends today's hand as a picture. The button keeps its place while the picture is drawn.
struct DailyHandShareButton: View {
    @Environment(\.learningLanguage) private var language
    let share: DailyHandShare
    @State private var image: UIImage?

    var body: some View {
        let shown = Image(uiImage: image ?? UIImage())
        ShareLink(item: shown,
                  message: Text(language.text("오늘의 한 판: 콜할까요, 폴드할까요? \(StoreLink.app.absoluteString)",
                                              "Today's hand: call or fold? \(StoreLink.app.absoluteString)")),
                  preview: SharePreview(language.text("오늘의 한 판", "Today's hand"), image: shown)) {
            Label(language.text("친구에게 보내기", "Send to a friend"), systemImage: "square.and.arrow.up")
        }
        .buttonStyle(GTOutlinedAction())
        .disabled(image == nil)
        .accessibilityHint(language.text("답은 빼고 문제만 보내요.", "Sends the question without the answer."))
        .accessibilityIdentifier("daily-hand-share")
        .task(id: language) {
            image = SharePicture.render(DailyHandCardView(spot: DailyHand.spot(for: share.day),
                                                          dateText: share.dateText, language: language))
        }
    }
}

struct DailyHandShare: Equatable {
    let day: DayKey
    let dateText: String
}
