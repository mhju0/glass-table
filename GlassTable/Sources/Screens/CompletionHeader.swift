// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import SwiftUI
import GlassTableDrills

extension MasteryTier {
    /// The stage words Progress already uses.
    func stageWord(_ language: LearningLanguage) -> String {
        switch self {
        case .attempted: language.text("막 시작", "Just started")
        case .familiar: language.text("익히는 중", "Getting familiar")
        case .proficient: language.text("능숙 단계", "Strong")
        case .mastered: language.text("숙달 단계", "Mastered")
        }
    }
}

/// A skill whose stage rose while the lesson ran.
struct StageRise: Equatable {
    let concept: Concept
    let from: MasteryTier
    let to: MasteryTier
}

/// D73: a passed lesson names the new ability, and the stage that moved when one did.
/// A short fade and scale of this block only; Reduce Motion shows it at once.
/// No confetti, mascot, streak or XP.
struct CompletionHeader: View {
    @Environment(\.learningLanguage) private var language
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(ProgressionModel.self) private var model
    @State private var shown = false
    @State private var feltOpened = false
    let outcome: String
    var rises: [StageRise] = []

    var body: some View {
        VStack(spacing: 0) {
            if !outcome.isEmpty || !rises.isEmpty || feltOpened { card }
        }
        .onAppear {
            announceNewFelt()
            #if DEBUG
            if ProcessInfo.processInfo.environment["GT_DEMO_FELT_NOTICE"] != nil { feltOpened = true }
            #endif
            guard !reduceMotion else { shown = true; return }
            withAnimation(.easeOut(duration: 0.4)) { shown = true }
        }
        .onChange(of: TableFelt.unlocked(in: model.state)) { _, _ in
            announceNewFelt()
        }
    }

    private var card: some View {
        let shape = RoundedRectangle(cornerRadius: GT.Radius.panel, style: .continuous)
        return VStack(alignment: .leading, spacing: GT.Space.compact) {
            if !outcome.isEmpty || !rises.isEmpty {
                Label {
                    Text(outcome.isEmpty
                         ? language.text("기술 단계가 올랐어요", "A skill moved up")
                         : language.text("이제 할 수 있어요", "You can now"))
                        .font(GT.title(20)).foregroundStyle(GT.onFelt)
                        .multilineTextAlignment(.leading)
                } icon: {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(GTBand.spotOnInk)
                }
                .accessibilityAddTraits(.isHeader)
            }
            if !outcome.isEmpty {
                // The size of the Learn card, which shows the same sentence before the lesson.
                Text(outcome).font(GT.body(GT.Typography.explanationSize)).foregroundStyle(GT.onFelt)
                    .lineSpacing(GT.Typography.bodyLineSpacing)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("completion-outcome")
            }
            if feltOpened {
                Text(language.text("새 펠트가 열렸어요 · 설정에서 바꿀 수 있어요",
                                   "New felt unlocked · change it in Settings"))
                    .font(GT.semibold(15)).foregroundStyle(GT.onFeltSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("completion-new-felt")
            }
            ForEach(rises, id: \.concept) { rise in
                VStack(alignment: .leading, spacing: 2) {
                    Text(skillNames(rise.concept, language: language).lead)
                    Text("\(rise.from.stageWord(language)) → \(rise.to.stageWord(language))")
                }
                .font(GT.semibold(15)).foregroundStyle(GT.onFeltSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("completion-stage-\(rise.concept.rawValue)")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(GT.Space.card)
        .background(GT.glass, in: shape)
        .overlay(shape.strokeBorder(GT.border, lineWidth: 1))
        .opacity(shown ? 1 : 0)
        .scaleEffect(shown ? 1 : 0.96, anchor: .top)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("completion-header")
    }

    private func announceNewFelt() {
        guard !FeltAnnouncements.newlyOpened(in: model.state).isEmpty else { return }
        feltOpened = true
        FeltAnnouncements.markTold(in: model.state)
    }
}
