import SwiftUI
import GlassTableDrills

struct OpponentPickerView: View {
    @Environment(\.learningLanguage) private var language
    @State private var selected: Archetype?
    let onStart: (Archetype) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(language.text("상대 고르기", "Choose an opponent"))
                .font(GT.title(28)).foregroundStyle(GT.ink)
            Text(language.text("어떤 스타일과 연습할까요? 실력 순서는 아니에요.", "Pick a style. These aren't difficulty levels."))
                .font(GT.body(14)).foregroundStyle(GT.inkSecondary)
            ForEach(Archetype.allCases, id: \.self) { opponent in
                Button { selected = opponent } label: {
                    TapCardLabel(title: opponent.beginnerTitle(in: language),
                                 detail: opponent.beginnerDescription(in: language))
                }
                .buttonStyle(GTPress())
                .accessibilityIdentifier("opponent-\(opponent.rawValue)")
            }
        }
        .sheet(item: $selected) { opponent in
            NavigationStack {
                OpponentDetailView(opponent: opponent, onClose: { selected = nil }) {
                    selected = nil
                    onStart(opponent)
                }
            }
            .gtSheetSurface()
            .presentationDetents([.large])
        }
        .onAppear {
            #if DEBUG
            if let raw = ProcessInfo.processInfo.environment["GT_DEMO_OPPONENT"] {
                selected = Archetype(rawValue: raw)
            }
            #endif
        }
    }
}

/// One style's habits in plain words, then the same habits in poker terms. `onStart`
/// adds the button that picks this style; the table setup's guide leaves it out.
/// The caller supplies the navigation stack. Pushed from a list, the leading edge
/// steps back to that list and close moves to the trailing edge.
struct OpponentDetailView: View {
    @Environment(\.learningLanguage) private var language
    @Environment(\.dismiss) private var dismiss
    let opponent: Archetype
    var pushed = false
    let onClose: () -> Void
    var onStart: (() -> Void)?
    @State private var showsTerms = false

    /// The habits in everyday words; the abbreviations sit behind "See it in poker terms".
    private var plainHabits: String {
        let hands = Int((opponent.vpip / 10).rounded())
        let share = opponent.vpip > 0 ? opponent.pfr / opponent.vpip : 0
        let raise = share >= 0.75 ? language.text("들어오면 대부분 먼저 올려요.", "When they join, they mostly raise first.")
            : share >= 0.4 ? language.text("들어오면 절반쯤은 먼저 올려요.", "When they join, they raise first about half the time.")
            : language.text("들어와도 대개 올리지 않고 따라가요.", "When they join, they mostly just call.")
        return language.text("10판 중 \(hands)판쯤 스스로 들어와요. ", "They join about \(hands) of every 10 hands by choice. ") + raise
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(opponent.beginnerTitle(in: language)).font(GT.title(28))
                    Text(opponent.beginnerDescription(in: language)).font(GT.body(16))
                }
                VStack(alignment: .leading, spacing: 18) {
                    Text(language.text("공용 카드가 나오기 전의 습관", "Starting habits"))
                        .font(GT.title(18))
                    scale(language.text("자발적으로 들어와요", "Chooses to join"), value: opponent.vpip)
                    scale(language.text("금액을 올려요", "Raises the price"), value: opponent.pfr)
                }
                VStack(alignment: .leading, spacing: 10) {
                    Text(language.text("이 상대의 습관", "This opponent's habits"))
                        .font(GT.title(18))
                    Text(plainHabits)
                        .font(GT.body(16))
                        .accessibilityIdentifier("opponent-plain-habits")
                    Button { withAnimation(.easeOut(duration: 0.15)) { showsTerms.toggle() } } label: {
                        HStack(spacing: 6) {
                            Text(language.text("포커 용어로 보기", "See it in poker terms"))
                            Image(systemName: showsTerms ? "chevron.up" : "chevron.down").imageScale(.small)
                                .accessibilityHidden(true)
                        }
                        .font(GT.semibold(15)).foregroundStyle(GT.inkSecondary)
                        .frame(minHeight: 44, alignment: .leading).contentShape(Rectangle())
                    }
                    .buttonStyle(GTPress())
                    .accessibilityValue(showsTerms ? language.text("펼침", "Expanded") : language.text("접힘", "Collapsed"))
                    .accessibilityIdentifier("opponent-terms")
                    if showsTerms {
                        Text("VPIP \(Int(opponent.vpip))% · PFR \(Int(opponent.pfr))%")
                            .font(GT.semibold(16).monospacedDigit())
                        Text(language.text("VPIP는 스스로 칩을 내고 들어오는 비율, PFR은 공용 카드 전에 올리는 비율이에요. 원래 이름은 \(KO.copula(opponent.name))", "VPIP is voluntary participation; PFR is raising before shared cards. The traditional name is \(opponent.rawValue)."))
                            .font(GT.body(15)).foregroundStyle(GT.inkSecondary)
                        Text(language.text("공개된 모델의 기준값이에요. 두 비율 모두 전체 핸드 기준이며, 실제 선택은 카드와 베팅 상황에 따라 달라져요. 관측한 성적이나 난이도가 아니에요.", "These are published model reference values, both measured per hand. Choices vary with cards and the betting situation. They aren't observed results or difficulty ratings."))
                            .font(GT.body(13)).foregroundStyle(GT.inkMuted)
                    }
                }
                .lineSpacing(GT.Typography.bodyLineSpacing)
                .fixedSize(horizontal: false, vertical: true)
                if let onStart {
                    PrimaryCTAButton(title: language.text("이 상대와 연습", "Practice with this opponent"),
                                  action: onStart)
                        .accessibilityIdentifier("opponent-start")
                }
            }
            .gtContentEdge()
        }
        .background(FeltBackground())
        .gtChrome(leading: {
            if pushed { ChromeButton.back(language.text("스타일 목록", "Styles"), { dismiss() }) }
            else { ChromeButton.close(onClose) }
        }, trailing: {
            if pushed { ChromeButton.close(onClose) }
        })
    }

    private func scale(_ title: String, value: Double) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title).font(GT.semibold(15))
            ProgressView(value: value, total: 100).tint(GT.cta)
            HStack {
                Text(language.text("드물게", "Rarely"))
                Spacer()
                Text(language.text("자주", "Often"))
            }
            .font(GT.body(12)).foregroundStyle(GT.inkSecondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title), \(Int(value))%")
    }
}

extension Archetype: @retroactive Identifiable {
    public var id: String { rawValue }
}
