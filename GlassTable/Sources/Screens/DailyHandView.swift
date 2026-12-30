// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import SwiftUI
import GlassTableDrills

/// Today's hand (D78): one call-or-fold decision dealt from the date, the same on every
/// device. The answer goes through the usual reveal, then says a new hand comes tomorrow.
/// Only the solved day is saved; nothing here is graded into skills or review.
struct DailyHandView: View {
    @Environment(ProgressionModel.self) private var model
    @Environment(\.learningLanguage) private var language
    let day: DayKey
    let onClose: () -> Void
    /// Fixed when the screen opens, so answering does not swap the question for the
    /// answered state while its reveal is still on screen.
    @State private var solvedAtOpen: Bool

    init(day: DayKey, solvedAtOpen: Bool, onClose: @escaping () -> Void) {
        self.day = day
        self.onClose = onClose
        _solvedAtOpen = State(initialValue: solvedAtOpen)
    }

    private var completion: DrillCompletion {
        DrillCompletion(buttonTitle: language.text("마치기", "Done"),
                        note: language.text("내일 새 판이 나와요", "New hand tomorrow"),
                        noteIdentifier: "daily-hand-tomorrow", buttonIdentifier: "daily-hand-finish",
                        share: DailyHandShare(day: day, dateText: dateText))
    }

    /// "12월 10일" / "Dec 10", from the day's own text so no time zone can shift it. The two
    /// parts stay on one line.
    private var dateText: String {
        let parts = day.raw.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, (1...12).contains(parts[1]) else { return day.raw }
        let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        return language.text("\(parts[1])월\u{00A0}\(parts[2])일", "\(months[parts[1] - 1])\u{00A0}\(parts[2])")
    }

    var body: some View {
        Group {
            if solvedAtOpen {
                DailyHandAnsweredView(spot: DailyHand.spot(for: day), dateText: dateText, completion: completion, onClose: onClose)
            } else {
                ConceptDrillView(concept: .callFold, seed: DailyHand.seed(for: day), index: 0,
                                 progressText: language.text("오늘의 한 판 · \(dateText)", "Today's hand · \(dateText)"),
                                 onCommit: { _ in
                    model.completeDailyHand(day: day, expectedEpoch: model.epoch)
                }, onAnswer: { _ in onClose() })
                .environment(\.drillCompletion, completion)
            }
        }
        .background(FeltBackground())
        // A drill's answer panel sits at the bottom edge; the tab bar would cover it.
        .toolbar(.hidden, for: .tabBar)
        .gtChrome(leading: {
            ChromeButton.back(language.text("배우기로", "Back to Learn")) { onClose() }
                .accessibilityIdentifier("daily-hand-back")
        })
        .accessibilityIdentifier(solvedAtOpen ? "daily-hand-answered" : "daily-hand")
    }
}

/// The hand again after it was answered. The answer itself is not kept, so this shows the
/// spot and what the numbers said, not a verdict on the learner.
private struct DailyHandAnsweredView: View {
    @Environment(\.learningLanguage) private var language
    @Environment(\.simpleQuestions) private var simple
    let spot: CallFoldSpot
    let dateText: String
    let completion: DrillCompletion
    let onClose: () -> Void

    var body: some View {
        let reveal = gradeCallFold(userCalls: spot.correctIsCall, spot: spot, language: language)
        DrillShell(title: "콜/폴드", progressText: language.text("오늘의 한 판 완료 · \(dateText)", "Today's hand done · \(dateText)")) {
            VStack(alignment: .leading, spacing: 6) {
                // This panel is taller than the question's. One row for both hands keeps the
                // price above it on a small phone.
                ThreeRegionCardTable(opponent: spot.villain, board: spot.board, hero: spot.hero,
                                     sideBySide: true)
                let unit = simple ? language.text("칩", " chips") : "bb"
                Text(language.text("팟 \(spot.pot)\(unit) · 상대 벳 \(spot.bet)\(unit)",
                                   "Pot \(spot.pot)\(unit) · Opponent bets \(spot.bet)\(unit)"))
                    .font(GT.title(15)).foregroundStyle(GT.onFelt).padding(.top, 12)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } sheet: {
            VStack(alignment: .leading, spacing: 12) {
                Text(spot.breaksEven ? language.text("이번 판은 어느 쪽이든 본전이에요", "Either choice breaks even here")
                     : spot.correctIsCall ? language.text("이번 판은 콜이 맞아요", "Calling is right here")
                     : language.text("이번 판은 폴드가 맞아요", "Folding is right here"))
                    .font(GT.title(GT.Typography.questionSize)).foregroundStyle(GT.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text(reveal.whyText)
                    .font(GT.body(GT.Typography.explanationSize)).foregroundStyle(GT.ink)
                    .fixedSize(horizontal: false, vertical: true)
                DrillCompletionNote(completion: completion)
                PrimaryCTAButton(title: language.text("닫기", "Close"), action: onClose)
                    .accessibilityIdentifier(completion.buttonIdentifier)
            }
        }
    }
}
