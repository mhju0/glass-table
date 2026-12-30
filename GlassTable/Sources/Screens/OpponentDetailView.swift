import SwiftUI
import GlassTableDrills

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
        let raise = share >= 0.75 ? language.text("참여하면 대부분은 따라가지 않고 먼저 올려요.", "When they join, they mostly raise first.")
            : share >= 0.4 ? language.text("참여하면 절반쯤은 따라가지 않고 먼저 올려요.", "When they join, they raise about half the time.")
            : language.text("참여해도 대개 올리지 않고 따라가요.", "When they join, they mostly just call.")
        return language.text("10판 중 \(hands)판쯤 스스로 참여해요. ", "They join about \(hands) in 10 hands by choice. ") + raise
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(opponent.beginnerTitle(in: language)).font(GT.title(28))
                    Text(opponent.beginnerDescription(in: language)).font(GT.body(16))
                }
                VStack(alignment: .leading, spacing: 18) {
                    Text(language.text("공용 카드가 나오기 전의 습관", "Habits before the shared cards"))
                        .font(GT.title(18))
                    scale(language.text("스스로 참여해요", "Chooses to join"), value: opponent.vpip)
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
                        Text(language.text("VPIP는 스스로 참여하는 비율, PFR은 공용 카드 전에 올리는 비율이에요. 원래 이름은 \(KO.copula(opponent.name))", "VPIP is how often they pay to join, PFR how often they raise preflop. Known as \(opponent.name(in: language))."))
                            .font(GT.body(15)).foregroundStyle(GT.inkSecondary)
                        Text(language.text("이 스타일에 정해 둔 기준 수치예요. 두 비율 모두 전체 핸드가 기준이고, 실제 선택은 카드와 베팅 상황에 따라 달라요. 실제 기록이나 난이도는 아니에요.", "These are this style's published targets, per hand dealt. Choices vary with cards and betting. They aren't results or difficulty levels."))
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
            .foregroundStyle(GT.onFelt)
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
