// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import SwiftUI
import GlassTableEngine
import GlassTableDrills

/// Learn five hand comparisons, then the actions on a turn.
/// The broader pot, blinds and street sequence stays available as optional depth.
struct FirstLessonView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.learningLanguage) private var language
    @Environment(ProgressionModel.self) private var model
    enum Context { case firstRun, resume, replay }
    private enum Step: Hashable {
        case welcome, teachPair, pot, blinds, actions, flow, bestFive
        case example, exampleAnswer, transfer, transferAnswer, wrapUp
        case comparison(Int), comparisonAnswer(Int)
    }

    let context: Context
    let onFinish: () -> Void
    /// Ends the guide in a quick game instead of the first lesson. Nil in a replay.
    let onPlay: (() -> Void)?
    let onSkip: () -> Void

    @State private var step: Step = .welcome
    @State private var answer: Int?
    @State private var history: [Step] = []
    @State private var returning = false
    @State private var submitted: [Step: Int] = [:]
    @State private var helped: Set<Step> = []
    /// A second pick on a comparison already answered: shown, never saved.
    @State private var practice: FirstLessonSnapshot.Response?
    @State private var comparisonVersion = FirstLesson.currentComparisonVersion
    @State private var variationSeed: UInt64 = 0
    @State private var rotationLoaded = false
    @State private var openingEpoch: UUID?
    @State private var pendingTransition: (step: Step, response: FirstLessonSnapshot.Response?)?
    @State private var pendingStop = false

    private var requiredComparisons: [FirstLesson.Comparison] { FirstLesson.requiredComparisons(seed: variationSeed, version: comparisonVersion) }
    private var exampleSpot: ShowdownSpot { requiredComparisons[0].spot }
    private var transferSpot: ShowdownSpot { requiredComparisons[1].spot }
    private var comparisons: [ShowdownSpot] { Array(requiredComparisons.dropFirst(2)).map(\.spot) }

    init(context: Context, startsAtExample: Bool = false, onFinish: @escaping () -> Void,
         onPlay: (() -> Void)? = nil, onSkip: @escaping () -> Void) {
        self.context = context
        self.onFinish = onFinish
        self.onPlay = onPlay
        self.onSkip = onSkip
        _step = State(initialValue: startsAtExample || context != .firstRun ? .teachPair : .welcome)
    }

    private func copy(_ key: FirstLessonCopy.Key) -> String {
        FirstLessonCopy.text(key, in: language)
    }

    var body: some View {
        let inlinePanel = dynamicTypeSize.isAccessibilitySize
        VStack(spacing: 0) {
            // The brand screen has no bar; its Skip sits under Start.
            if step == .welcome {
                if !inlinePanel { Color.clear.frame(height: 44) }
            }
            else { header.dynamicTypeSize(...DynamicTypeSize.accessibility1) }
            GeometryReader { geo in
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: GT.Space.section) {
                            content.id(Self.lessonTop)
                            if inlinePanel, step != .welcome {
                                ActionSheet(band: panelBand, collapsible: false) { panel }
                            }
                        }
                            .padding(.horizontal, 18).padding(.vertical, 12)
                            .frame(maxWidth: .infinity, minHeight: geo.size.height, alignment: step == .welcome ? .center : .top)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .onChange(of: step) { previousStep, nextStep in
                        let target: String
                        if responseIndex(nextStep) != nil {
                            target = Self.comparisonFeedback
                        } else if comparisonNumber(previousStep) != comparisonNumber(nextStep)
                                    || responseIndex(previousStep) != nil {
                            target = Self.lessonTop
                        } else {
                            return
                        }
                        withAnimation(reduceMotion ? nil : GT.Motion.change) {
                            proxy.scrollTo(target, anchor: .top)
                        }
                    }
                }
            }
            if step == .welcome {
                brandStart
            } else if !inlinePanel {
                ActionSheet(band: panelBand, collapsible: false) {
                    VStack(alignment: .leading, spacing: GT.Space.related) { panel }
                }
                .layoutPriority(1)
            }
        }
        .disabled(model.saveError != nil)
        .background {
            if step == .welcome { Color(hex: 0x153D33).ignoresSafeArea() }
            else { FeltBackground() }
        }
        .modifier(ProgressSaveNotice())
        .onChange(of: model.saveError) { previous, current in
            if previous != nil, current == nil { continueAfterRetry() }
        }
        .onChange(of: model.epoch) { _, _ in
            pendingTransition = nil
            pendingStop = false
        }
        .onDisappear { model.isShowingBrandWelcome = false }
        .onChange(of: step) { old, next in
            model.isShowingBrandWelcome = next == .welcome
            if returning { returning = false }
            else if old != .welcome { history.append(old) }
        }
        .overlay(alignment: .leading) {
            Color.clear.frame(width: 28)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 45).onEnded { gesture in
                    if gesture.translation.width > 80,
                       abs(gesture.translation.height) < 70 { previous() }
                })
                .allowsHitTesting(!history.isEmpty)
                .accessibilityHidden(true)
        }
        .onAppear {
            if !rotationLoaded {
                openingEpoch = model.epoch
                if context != .replay, let saved = model.state.pendingFirstLesson {
                    restore(saved)
                } else {
                    variationSeed = GuideExampleRotation.next("firstLesson")
                    if context != .replay {
                        _ = model.beginFirstLesson(seed: variationSeed, expectedEpoch: model.epoch)
                    }
                }
                rotationLoaded = true
            }
            #if DEBUG
            switch ProcessInfo.processInfo.environment["GT_DEMO_FIRST_LESSON"] {
            case "pot": step = .pot
            case "blinds": step = .blinds
            case "actions": step = .actions
            case "flow": step = .flow
            case "best": step = .bestFive
            case "wrap-up": step = .wrapUp
            case "teach-pair": step = .teachPair
            case "checkpoint", "preference": step = .comparison(0)
            case "example-help": answer = nil; helped.insert(.exampleAnswer); step = .exampleAnswer
            case "example": step = .example
            case "example-answer": answer = 0; step = .exampleAnswer
            case "example-wrong": answer = 1; step = .exampleAnswer
            case "transfer": step = .transfer
            case "transfer-answer": answer = 1; step = .transferAnswer
            default:
                let capture = ProcessInfo.processInfo.environment["GT_DEMO_FIRST_LESSON"] ?? ""
                let answered = capture.hasPrefix("comparison-answer-")
                let prefix = answered ? "comparison-answer-" : "comparison-"
                if capture.hasPrefix(prefix), let index = Int(capture.dropFirst(prefix.count)), (0..<5).contains(index) {
                    variationSeed = 0
                    if answered { answer = requiredComparisons[index].spot.winner }
                    switch index {
                    case 0: step = answered ? .exampleAnswer : .example
                    case 1: step = answered ? .transferAnswer : .transfer
                    default: step = answered ? .comparisonAnswer(index - 2) : .comparison(index - 2)
                    }
                }
            }
            #endif
            model.isShowingBrandWelcome = step == .welcome
        }
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: GT.Space.compact) {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 10) {
                    headerTitle
                    headerAction.frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                HStack(alignment: .center) {
                    headerTitle
                    Spacer(minLength: 12)
                    headerAction
                }
            }
            if let comparisonIndex {
                LessonProgressSegments(total: requiredComparisons.count,
                                       current: comparisonIndex,
                                       completed: viewedComparisons)
            }
        }
        .padding(.horizontal, 18).padding(.vertical, 10)
    }

    private func stop() {
        guard model.saveError == nil, context == .replay || openingEpoch == model.epoch else { return }
        pendingStop = context != .replay
        onSkip()
        if model.saveError == nil { pendingStop = false }
    }

    private func continueAfterRetry() {
        guard context != .replay, openingEpoch == model.epoch else { return }
        if pendingStop {
            pendingStop = false
            if model.state.openingDismissed == true { onSkip() }
        } else if let pendingTransition {
            if let saved = model.state.pendingFirstLesson,
               saved.variationSeed == variationSeed,
               saved.step == savedStep(pendingTransition.step),
               pendingTransition.response == nil || responseIndex(pendingTransition.step).map({ saved.responses[$0] == pendingTransition.response }) == true {
                self.pendingTransition = nil
                restore(saved)
            } else {
                self.pendingTransition = nil
                transition(to: pendingTransition.step, response: pendingTransition.response)
            }
        }
    }

    private func finish(_ leave: () -> Void) {
        guard model.saveError == nil, context == .replay || openingEpoch == model.epoch else { return }
        leave()
    }

    /// An answered comparison reopens as its question, unanswered, on the same cards.
    private func previous() {
        guard var prior = history.last else { return }
        var drop = 1
        if let question = questionStep(prior) {
            prior = question
            if history.dropLast().last == question { drop = 2 }
        }
        guard transition(to: prior) else { return }
        history.removeLast(drop)
        returning = true
    }

    private func questionStep(_ value: Step) -> Step? {
        switch value {
        case .exampleAnswer: .example
        case .transferAnswer: .transfer
        case .comparisonAnswer(let index): .comparison(index)
        default: nil
        }
    }

    private func savedStep(_ value: Step) -> FirstLessonSnapshot.Step {
        switch value {
        case .welcome: .welcome
        case .teachPair: .teachPair
        case .example: .example
        case .exampleAnswer: .exampleAnswer
        case .transfer: .transfer
        case .transferAnswer: .transferAnswer
        case .comparison(0): .comparison0
        case .comparison(1): .comparison1
        case .comparison: .comparison2
        case .comparisonAnswer(0): .comparisonAnswer0
        case .comparisonAnswer(1): .comparisonAnswer1
        case .comparisonAnswer: .comparisonAnswer2
        case .actions: .actions
        case .wrapUp: .wrapUp
        case .pot: .pot
        case .blinds: .blinds
        case .flow: .flow
        case .bestFive: .bestFive
        }
    }

    private func localStep(_ value: FirstLessonSnapshot.Step) -> Step {
        switch value.rawValue {
        case "welcome": .teachPair
        case "teachPair": .teachPair
        case "example": .example
        case "exampleAnswer": .exampleAnswer
        case "transfer": .transfer
        case "transferAnswer": .transferAnswer
        case "checkpoint", "preference": .comparison(0)
        case "comparison0": .comparison(0)
        case "comparison1": .comparison(1)
        case "comparison2": .comparison(2)
        case "comparisonAnswer0": .comparisonAnswer(0)
        case "comparisonAnswer1": .comparisonAnswer(1)
        case "comparisonAnswer2": .comparisonAnswer(2)
        case "actions": .actions
        case "pot": .pot
        case "blinds": .blinds
        case "flow": .flow
        case "bestFive": .bestFive
        default: .wrapUp
        }
    }

    private func answerStep(_ index: Int) -> Step {
        switch index {
        case 0: .exampleAnswer
        case 1: .transferAnswer
        default: .comparisonAnswer(index - 2)
        }
    }

    private func responseIndex(_ value: Step) -> Int? {
        switch value {
        case .exampleAnswer: 0
        case .transferAnswer: 1
        case .comparisonAnswer(let index): index + 2
        default: nil
        }
    }

    private func restore(_ saved: FirstLessonSnapshot) {
        variationSeed = saved.variationSeed
        comparisonVersion = saved.comparisonVersion
        submitted = [:]
        helped = []
        practice = nil
        returning = localStep(saved.step) != step
        step = localStep(saved.step)
        for (index, response) in saved.responses {
            let target = answerStep(index)
            switch response {
            case .choice(let choice): submitted[target] = choice
            case .demonstrated: helped.insert(target)
            }
        }
        answer = submitted[step]
        let route: [Step] = [.teachPair, .example, .exampleAnswer, .transfer, .transferAnswer,
                             .comparison(0), .comparisonAnswer(0), .comparison(1),
                             .comparisonAnswer(1), .comparison(2), .comparisonAnswer(2), .actions, .wrapUp]
        if let index = route.firstIndex(of: step) { history = Array(route.prefix(index)) }
        else {
            let optional: [Step] = [.wrapUp, .pot, .blinds, .flow, .bestFive]
            history = Array(route.dropLast()) + Array(optional.prefix { $0 != step })
        }
    }

    @discardableResult
    private func transition(to target: Step, response: FirstLessonSnapshot.Response? = nil) -> Bool {
        guard model.saveError == nil else { return false }
        // The first pick on a comparison stays; picking again after Previous is practice.
        let isPractice = response != nil && submitted[target] != nil
        var responses: [Int: FirstLessonSnapshot.Response] = [:]
        for index in 0..<5 {
            let target = answerStep(index)
            if helped.contains(target) { responses[index] = .demonstrated }
            else if let value = submitted[target] { responses[index] = .choice(value) }
        }
        if let response, !isPractice, let index = responseIndex(target) { responses[index] = response }
        if context != .replay {
            guard let openingEpoch else { return false }
            if model.state.pendingFirstLesson == nil {
                guard model.beginFirstLesson(seed: variationSeed, expectedEpoch: openingEpoch) else {
                    pendingTransition = (target, response)
                    return false
                }
            }
            let snapshot = FirstLessonSnapshot(variationSeed: variationSeed, step: savedStep(target), responses: responses, comparisonVersion: comparisonVersion)
            guard model.saveFirstLesson(snapshot, expectedEpoch: openingEpoch) else {
                pendingTransition = (target, response)
                return false
            }
        }
        pendingTransition = nil
        practice = isPractice ? response : nil
        if let practice {
            if case .choice(let value) = practice { answer = value } else { answer = nil }
        } else if let response {
            switch response {
            case .choice(let value): submitted[target] = value; helped.remove(target); answer = value
            case .demonstrated: submitted.removeValue(forKey: target); helped.insert(target); answer = nil
            }
        } else { answer = submitted[target] }
        step = target
        return true
    }

    private var headerTitle: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(copy(.title))
                .font(GT.title(22)).foregroundStyle(GT.onFelt)
                .fixedSize(horizontal: false, vertical: true)
            if let progressText {
                Text(progressText)
                    .font(GT.body(13).monospacedDigit()).foregroundStyle(GT.onFeltSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel(progressSpoken ?? progressText)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var headerAction: some View {
        ChromeTextButton(title: context == .firstRun ? copy(.skip) : copy(.close), action: stop)
            .accessibilityIdentifier(context == .firstRun ? "firstLesson.skip" : "firstLesson.close")
    }

    private func withPrevious(@ViewBuilder _ action: () -> some View) -> some View {
        GTStepRow(previous: history.isEmpty ? nil : previous, previousID: "firstLesson.previous",
                  action: action)
    }

    /// Optional table rules have their own count, separate from the warm-up.
    private var rulePage: Int? {
        switch step {
        case .pot: 1
        case .blinds: 2
        case .flow: 3
        case .bestFive: 4
        default: nil
        }
    }

    private var progressText: String? {
        switch step {
        case .welcome: return nil
        case .teachPair: return language.text("페어 알아보기", "Explore a pair")
        case .example, .exampleAnswer: return language.text("비교 1/5", "Comparison 1/5")
        case .transfer, .transferAnswer: return language.text("비교 2/5", "Comparison 2/5")
        case .comparison(let i), .comparisonAnswer(let i): return language.text("비교 \(i + 3)/5", "Comparison \(i + 3)/5")
        case .actions: return language.text("내 차례의 행동", "Actions on your turn")
        case .wrapUp: return language.text("안내 마치기", "Finish the guide")
        default: return rulePage.map { language.text("테이블 규칙 \($0)/4", "Table rules \($0)/4") }
        }
    }

    private var progressSpoken: String? {
        rulePage.map { language.text("추가 안내 4단계 중 \($0)단계", "Optional step \($0) of 4") }
    }

    private var comparisonIndex: Int? { comparisonNumber(step) }

    private func comparisonNumber(_ step: Step) -> Int? {
        switch step {
        case .example, .exampleAnswer: 0
        case .transfer, .transferAnswer: 1
        case .comparison(let index), .comparisonAnswer(let index): index + 2
        default: nil
        }
    }

    private var viewedComparisons: Set<Int> {
        Set(requiredComparisons.indices.filter { index in
            let reveal = answerStep(index)
            return reveal == step || submitted[reveal] != nil || helped.contains(reveal)
        })
    }

    // MARK: Steps

    @ViewBuilder
    private var content: some View {
        switch step {
        case .welcome: welcome
        case .teachPair: teachPair
        case .pot: potPage
        case .blinds: blindsPage
        case .actions: actionsPage
        case .flow: flowPage
        case .bestFive: bestFivePage
        case .wrapUp: wrapUpPage
        case .example: question(spot: exampleSpot)
        case .exampleAnswer: answerContent(spot: exampleSpot)
        case .transfer: question(spot: transferSpot)
        case .transferAnswer: answerContent(spot: transferSpot)
        case .comparison(let i): question(spot: comparisons[i])
        case .comparisonAnswer(let i): answerContent(spot: comparisons[i])
        }
    }

    @ViewBuilder
    private var panel: some View {
        switch step {
        case .welcome:
            PrimaryCTAButton(title: copy(.startWelcome)) {
                transition(to: .teachPair)
            }
            .accessibilityIdentifier("firstLesson.start")
        case .teachPair: nextButton { transition(to: .example) }
        case .pot: nextButton { transition(to: .blinds) }
        case .blinds: nextButton { transition(to: .flow) }
        case .actions: nextButton { transition(to: .wrapUp) }
        case .flow: nextButton { transition(to: .bestFive) }
        case .bestFive: nextButton { transition(to: .wrapUp) }
        case .wrapUp:
            VStack(spacing: GT.Space.compact) {
                withPrevious {
                    PrimaryCTAButton(title: finishTitle) { finish(onFinish) }
                        .accessibilityIdentifier("firstLesson.finish")
                }
                if let onPlay {
                    Button { finish(onPlay) } label: {
                        Text(language.text("먼저 빠른 게임 해 보기", "Play a quick game first"))
                            .font(GT.semibold(15)).underline()
                            .foregroundStyle(GT.onFelt)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(GTPress())
                    .accessibilityIdentifier("firstLesson.play")
                }
            }
        case .example, .transfer, .comparison: comparisonHelp
        case .exampleAnswer: nextComparisonButton(isTransfer: false)
        case .transferAnswer: nextComparisonButton(isTransfer: true)
        case .comparisonAnswer: nextComparisonButton(isTransfer: true)
        }
    }

    /// Green after a right answer, red after a wrong one; the neutral glass otherwise.
    private var panelBand: GradeBand? {
        switch step {
        case _ where showsHelp: nil
        case .exampleAnswer: isCorrect(exampleSpot) ? .spotOn : .off
        case .transferAnswer: isCorrect(transferSpot) ? .spotOn : .off
        case .comparisonAnswer(let i): isCorrect(comparisons[i]) ? .spotOn : .off
        default: nil
        }
    }

    private func isCorrect(_ spot: ShowdownSpot) -> Bool { answer == spot.winner }

    private var showsHelp: Bool { practice.map { $0 == .demonstrated } ?? helped.contains(step) }

    private var brandStart: some View {
        VStack(spacing: 8) {
            Button { transition(to: .teachPair) } label: {
                Text(language.text("안내 시작하기", "Start the guide"))
                    .font(GT.semibold(GT.Typography.buttonSize))
                    .foregroundStyle(Color(hex: 0x241B0E))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, 16).padding(.horizontal, 18)
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .background(Color(hex: 0xEDC17F), in: RoundedRectangle(cornerRadius: GT.Radius.control))
            }
            .buttonStyle(GTPress())
            .accessibilityIdentifier("firstLesson.start")
            Button(action: stop) {
                Text(language.text("안내 건너뛰기", "Skip the guide"))
                    .font(GT.semibold(15)).foregroundStyle(Color(hex: 0xC8D6D0))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, 12).padding(.horizontal, 18)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .overlay {
                        RoundedRectangle(cornerRadius: GT.Radius.control)
                            .strokeBorder(Color(hex: 0xC8D6D0).opacity(0.35), lineWidth: 1)
                    }
                    .contentShape(Rectangle())
            }
            .buttonStyle(GTPress())
            .accessibilityIdentifier("firstLesson.skip")
        }
        .padding(.horizontal, GT.Space.screen).padding(.vertical, GT.Space.screen)
    }

    private var welcome: some View {
        VStack(spacing: GT.Space.section) {
            if !dynamicTypeSize.isAccessibilitySize {
                // The felt and two hands are the first impression (F01).
                VStack(spacing: GT.Space.related) {
                    CardRow(cards: [Card(rank: 12, suit: 2), Card(rank: 12, suit: 3)])
                    Text("VS").font(GT.semibold(13)).foregroundStyle(Color(hex: 0xC8D6D0))
                    CardRow(cards: [Card(rank: 14, suit: 0), Card(rank: 13, suit: 1)])
                }
                .padding(.vertical, GT.Space.section).padding(.horizontal, GT.Space.screen)
                .background {
                    Ellipse().fill(GT.tableFelt)
                        .overlay(Ellipse().strokeBorder(GT.tableFeltDeep, lineWidth: 3))
                }
                .accessibilityHidden(true)
                .accessibilityIdentifier("firstLesson.welcomeCards")
            }
            Text("Glass Table")
                .font(GT.semibold(34)).foregroundStyle(Color(hex: 0xF4F0E6))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("firstLesson.welcome")
                .accessibilityAddTraits(.isHeader)
            Text(language.text("두 패를 비교하며 홀덤을 배워요.", "Learn Hold'em by comparing two hands."))
                .font(GT.body(17))
                .foregroundStyle(Color(hex: 0xC8D6D0))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            // The number comes from the lesson's own question count, never a fixed promise.
            Text(language.text("첫 레슨은 \(FirstLesson.estimatedMinutes)분이면 끝나요",
                               "The first lesson takes about \(FirstLesson.estimatedMinutes) minutes"))
                .font(GT.semibold(15))
                .foregroundStyle(Color(hex: 0xC8D6D0))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("firstLesson.timePromise")
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, GT.Space.screen)
    }

    private var teachPair: some View {
        VStack(alignment: .leading, spacing: GT.Space.section) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: GT.Space.section) { pairSignature }
                VStack(alignment: .leading, spacing: GT.Space.related) { pairSignature }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, GT.Space.related)
            .overlay(alignment: .bottom) { Rectangle().fill(GT.border).frame(height: 1) }
            intro(language.text("같은 숫자 두 장이 페어예요", "Two matching ranks make a pair"),
                  language.text("페어가 있는 패는 아무것도 없는 패를 이겨요. 다음에는 두 패를 직접 비교해 봐요.",
                                "A pair beats a hand with nothing. Next, compare two hands yourself."), identifier: "firstLesson.teachPair.heading")
            Text(language.text("A, K, Q, J도 같은 글자 두 장이면 페어예요.",
                               "A, K, Q and J work too: two alike make a pair."))
                .font(GT.body(17)).foregroundStyle(GT.onFeltSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("firstLesson.teachPair.letters")
        }
    }

    @ViewBuilder
    private var pairSignature: some View {
        CardRow(cards: [Card(rank: 14, suit: 0), Card(rank: 14, suit: 1)])
        Text(language.text("페어", "A pair"))
            .font(GT.semibold(24)).foregroundStyle(GT.ink)
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Rule screens

    private func intro(_ title: String, _ body: String, identifier: String = "") -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Group {
                switch identifier {
                case "firstLesson.teachPair.heading":
                    LessonPairedText(korean: ["같은 숫자나 글자", "두 장이면 페어예요"], english: ["Two matching numbers", "or letters make a pair"])
                default: Text(title).fixedSize(horizontal: false, vertical: true)
                }
            }
                .accessibilityIdentifier(identifier)
                .font(GT.title(28)).foregroundStyle(GT.onFelt)
                .accessibilityAddTraits(.isHeader)
            Text(body).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier(identifier.replacingOccurrences(of: ".heading", with: ".body"))
                .font(GT.body(GT.Typography.explanationSize)).foregroundStyle(GT.onFeltSecondary)
                .lineSpacing(GT.Typography.bodyLineSpacing)
        }
    }

    private var potPage: some View {
        VStack(alignment: .leading, spacing: GT.Space.section) {
            intro(language.text("포커는 팟을 가져가는 게임이에요", "Poker is about winning the pot"),
                  language.text("매 판 가운데 모이는 칩을 팟이라고 해요. 팟을 가져가는 방법은 두 가지예요.",
                                "The chips in the middle of each hand are the pot. There are two ways to win it."))
            VStack(alignment: .leading, spacing: 16) {
                numberedRow(1, title: language.text("모두 폴드시키기", "Everyone else folds"),
                            detail: language.text("다른 사람이 모두 카드를 내려놓으면(폴드) 카드를 보여주지 않고 이겨요.",
                                                  "If everyone else gives up their cards (folds), you win without showing yours."))
                numberedRow(2, title: language.text("끝까지 가서 비교하기", "Best hand at the end"),
                            detail: language.text("마지막까지 남은 사람끼리 패를 보여주고, 더 좋은 패가 이겨요.",
                                                  "Players still in at the end show their hands, and the better hand wins."))
            }
            .gtInset(GT.Space.card, firstText: .title(16)).frame(maxWidth: .infinity, alignment: .leading)
            .gtCard(radius: GT.Radius.panel)
        }
    }

    private func numberedRow(_ number: Int, title: String, detail: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text("\(number)")
                .font(GT.title(15).monospacedDigit()).foregroundStyle(GT.green)
                .frame(minWidth: 20, alignment: .leading)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(GT.title(16)).foregroundStyle(GT.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text(detail).font(GT.body(14)).foregroundStyle(GT.inkSecondary)
                    .lineSpacing(GT.Typography.bodyLineSpacing)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var blindsPage: some View {
        VStack(alignment: .leading, spacing: GT.Space.section) {
            intro(language.text("블라인드를 내고 카드 2장을 받아요", "Blinds go in, then two cards each"),
                  language.text("카드를 받기 전에 두 사람이 1칩, 2칩을 먼저 내요. 그래서 팟은 처음부터 비어 있지 않아요.",
                                "Before the deal, two players put in 1 chip and 2 chips, so the pot is never empty."))
            VStack(spacing: GT.Space.section) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) { blindTokens }
                    VStack(spacing: 10) { blindTokens }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(language.text("스몰 블라인드 1칩, 빅 블라인드 2칩, 팟 3칩",
                                                  "Small blind 1 chip, big blind 2 chips, pot 3 chips"))
                Text(language.text("SB는 스몰(작은) 블라인드, BB는 빅(큰) 블라인드예요.",
                                   "SB is the small blind; BB is the big blind."))
                    .font(GT.body(13)).foregroundStyle(GT.onFeltSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                VStack(spacing: 9) {
                    SectionLabel(text: copy(.heroCards))
                    CardRow(cards: HoldemBasics.hole)
                }
                .accessibilityElement(children: .contain)
            }
            .frame(maxWidth: .infinity)
            Text(language.text("내 카드 2장은 나만 봐요. 다른 사람도 각자 2장씩 받아요.",
                               "Only you see your two cards. Everyone else gets two of their own."))
                .font(GT.body(GT.Typography.explanationSize)).foregroundStyle(GT.onFeltSecondary)
                .lineSpacing(GT.Typography.bodyLineSpacing)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private var blindTokens: some View {
        chipToken("SB", language.text("1칩", "1 chip"))
        chipToken("BB", language.text("2칩", "2 chips"))
        Image(systemName: "arrow.right")
            .font(.system(size: 15, weight: .semibold)).foregroundStyle(GT.onFeltSecondary)
            .rotationEffect(dynamicTypeSize.isAccessibilitySize ? .degrees(90) : .zero)
        chipToken(language.text("팟", "Pot"), language.text("3칩", "3 chips"), filled: true)
    }

    private func chipToken(_ name: String, _ amount: String, filled: Bool = false) -> some View {
        VStack(spacing: 1) {
            Text(name).font(GT.title(16))
            Text(amount).font(GT.body(13).monospacedDigit())
        }
        .foregroundStyle(filled ? GT.onCTA : GT.onFelt)
        .padding(.horizontal, 14).padding(.vertical, 8)
        .frame(minWidth: 72)
        .background(filled ? AnyShapeStyle(GT.cta) : AnyShapeStyle(Color.clear),
                    in: RoundedRectangle(cornerRadius: GT.Radius.control, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: GT.Radius.control, style: .continuous)
                .strokeBorder(filled ? Color.clear : GT.border, lineWidth: 1)
        }
    }

    private var actionsPage: some View {
        VStack(alignment: .leading, spacing: GT.Space.section) {
            intro(language.text("내 차례엔 넷 중 하나를 골라요", "On your turn, pick one of four"),
                  language.text("행동은 한 사람씩 돌아가며 해요.", "Players act one at a time, in turn."))
            VStack(spacing: 0) {
                let rows = [
                    (language.text("폴드", "Fold"),
                     language.text("카드를 내려놓고 이번 판을 포기해요.", "Give up your cards and this hand.")),
                    (language.text("체크", "Check"),
                     language.text("아무도 걸지 않았으면, 칩을 내지 않고 넘겨요.", "If no one has bet, pass without adding chips.")),
                    (language.text("콜", "Call"),
                     language.text("앞사람이 건 만큼 똑같이 내요.", "Match the chips someone has bet.")),
                    (language.text("벳 · 레이즈", "Bet · Raise"),
                     language.text("먼저 걸거나, 이미 건 금액을 올려요.", "Put chips in first, or raise a bet already made.")),
                ]
                ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                    actionRow(row.0, row.1)
                    if index < rows.count - 1 { Rectangle().fill(GT.border).frame(height: 1) }
                }
            }
            .padding(.horizontal, GT.Space.card)
            .gtCard(radius: GT.Radius.panel)
        }
    }

    @ViewBuilder
    private func actionRow(_ name: String, _ detail: String) -> some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 3) { actionRowContent(name, detail) }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 12) { actionRowContent(name, detail) }
            }
        }
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func actionRowContent(_ name: String, _ detail: String) -> some View {
        Text(name).font(GT.title(16)).foregroundStyle(GT.ink)
            .frame(minWidth: dynamicTypeSize.isAccessibilitySize ? 0 : 86, alignment: .leading)
        Text(detail).font(GT.body(14)).foregroundStyle(GT.inkSecondary)
            .lineSpacing(GT.Typography.bodyLineSpacing)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// The whole hand on one screen: each street's cards, then its betting round.
    private var flowPage: some View {
        VStack(alignment: .leading, spacing: GT.Space.section) {
            intro(language.text("카드가 나올 때마다 베팅해요", "A round of betting after each deal"),
                  language.text("공용 카드 5장은 세 번에 나눠 펼쳐요. 펼칠 때마다 한 바퀴씩 베팅하고, 폴드하지 않은 사람만 다음으로 가요.",
                                "The five shared cards arrive in three steps. Each step gets a round of betting, and only players who haven't folded go on."))
            VStack(spacing: 0) {
                let board = HoldemBasics.board
                let streets: [(String, String, [Card])] = [
                    (language.text("프리플랍", "Preflop"), language.text("내 카드 2장만 보고", "Your two cards only"), HoldemBasics.hole),
                    (language.text("플랍", "Flop"), language.text("공용 카드 3장", "Three shared cards"), Array(board[0..<3])),
                    (language.text("턴", "Turn"), language.text("공용 카드 1장 더", "One more shared card"), [board[3]]),
                    (language.text("리버", "River"), language.text("마지막 공용 카드", "The last shared card"), [board[4]]),
                ]
                ForEach(Array(streets.enumerated()), id: \.offset) { _, street in
                    streetRow(street.0, street.1, cards: street.2)
                    Rectangle().fill(GT.border).frame(height: 1)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(language.text("쇼다운", "Showdown")).font(GT.title(16)).foregroundStyle(GT.ink)
                    Text(language.text("남은 사람끼리 패를 비교해요", "Players still in compare hands"))
                        .font(GT.body(13.5)).foregroundStyle(GT.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
            }
            .padding(.horizontal, GT.Space.card)
            .gtCard(radius: GT.Radius.panel)
        }
    }

    private func streetRow(_ name: String, _ detail: String, cards: [Card]) -> some View {
        let label = VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Text(name).font(GT.title(16)).foregroundStyle(GT.ink)
                Text(language.text("→ 베팅", "→ betting"))
                    .font(GT.semibold(12)).foregroundStyle(GT.inkSecondary)
                    .padding(.horizontal, 7).padding(.vertical, 2)
                    .overlay(Capsule().strokeBorder(GT.border, lineWidth: 1))
            }
            Text(detail).font(GT.body(13.5)).foregroundStyle(GT.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        let row = HStack(spacing: 4) {
            ForEach(Array(cards.enumerated()), id: \.offset) { _, card in
                PlayingCardView(card: card, size: 40)
            }
        }
        return Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 8) { label; row }
            } else {
                HStack(spacing: 10) { label; Spacer(minLength: 6); row }
            }
        }
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([name, detail, cards.map { $0.spoken(in: language) }.joined(separator: ", "),
                             language.text("베팅", "betting")].joined(separator: ", "))
    }

    private var bestFivePage: some View {
        VStack(alignment: .leading, spacing: GT.Space.section) {
            intro(language.text("7장 중 가장 좋은 5장만 세요", "Only your best five of seven count"),
                  language.text("내 카드 2장과 공용 카드 5장, 모두 7장이에요. 이 중 가장 좋은 5장으로만 겨루고, 나머지 2장은 쓰지 않아요.",
                                "Your two cards plus five shared cards make seven. Only the best five compete; the other two don't count."))
            VStack(alignment: .center, spacing: 12) {
                VStack(spacing: 9) {
                    sevenCards(hole: HoldemBasics.hole, board: HoldemBasics.board, size: 54)
                    if dynamicTypeSize.isAccessibilitySize {
                        // The fixed-width captions would break words at these sizes.
                        Text(language.text("앞의 2장이 내 카드예요.", "The first two are yours."))
                            .font(GT.semibold(12)).foregroundStyle(GT.onFeltSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityHidden(true)
                    } else {
                        sevenCardCaptions(size: 54)
                    }
                }
                Text(DrillTerms.hand(HoldemBasics.bestBrief, in: language))
                    .font(GT.title(20)).foregroundStyle(GT.onFelt)
                    .accessibilityIdentifier("firstLesson.bestHand")
            }
            .frame(maxWidth: .infinity)
            VStack(alignment: .leading, spacing: 10) {
                Text(language.text("테두리가 있는 5장만 이 패에 들어가요. 흐린 2장은 이번에 쓰지 않아요.",
                                   "Only the five outlined cards make this hand. The two faded cards don't play."))
                Text(language.text("내 카드는 2장, 1장, 또는 하나도 안 써도 돼요.",
                                   "You can use both of your cards, one or none."))
                Text(language.text("두 사람의 가장 좋은 5장이 같으면 팟을 나눠요.",
                                   "If both best fives are equal, the pot is split."))
                    .accessibilityIdentifier("firstLesson.splitPot")
            }
            .font(GT.body(GT.Typography.explanationSize)).foregroundStyle(GT.ink)
            .lineSpacing(GT.Typography.explanationLineSpacing)
            .fixedSize(horizontal: false, vertical: true)
            .gtInset(GT.Space.card, firstText: .body(16)).frame(maxWidth: .infinity, alignment: .leading)
            .gtCard(radius: GT.Radius.panel)
        }
    }

    private var wrapUpPage: some View {
        VStack(alignment: .leading, spacing: GT.Space.section) {
            intro(language.text("다섯 가지 비교를 해 봤어요", "Five comparisons done"),
                  language.text("여기까지가 첫 게임에 필요한 규칙이에요.",
                                "These are the rules a first game needs."))
            VStack(alignment: .leading, spacing: 14) {
                checkRow(language.text("족보가 높은 패가 이겨요", "The higher hand type wins"))
                checkRow(language.text("같은 족보면 높은 숫자부터 비교해요", "If the types match, compare the ranks"))
                checkRow(language.text("내 차례에는 체크, 벳, 콜, 레이즈, 폴드", "Your turn: check, bet, call, raise or fold"))
                SecondaryCTAButton(title: language.text("한 판의 흐름 더 보기", "Explore how a hand runs")) { transition(to: .pot) }
                    .accessibilityIdentifier("firstLesson.moreRules")
            }
            .gtInset(GT.Space.card, firstText: .semibold(15)).frame(maxWidth: .infinity, alignment: .leading)
            .gtCard(radius: GT.Radius.panel)
            if opensUnitA || opensBasics {
                Text(opensUnitA
                     ? language.text("이제 내 카드와 공용 카드를 구분해 볼까요?",
                                     "Next, tell your cards from the shared ones.")
                     : language.text("다음은 족보예요. 어떤 5장이 더 강한지 알아봐요.",
                                     "Next, see which hands rank highest."))
                    .font(GT.body(GT.Typography.explanationSize)).foregroundStyle(GT.onFeltSecondary)
                    .lineSpacing(GT.Typography.bodyLineSpacing)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(copy(.responsibleNote))
                .font(GT.body(13)).foregroundStyle(GT.onFeltMuted)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("wrapUp-responsible")
        }
    }

    private func checkRow(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: "checkmark")
                .font(.system(size: 14, weight: .bold)).foregroundStyle(GT.green)
                .accessibilityHidden(true)
            Text(text).font(GT.semibold(15)).foregroundStyle(GT.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var opensUnitA: Bool {
        context != .replay && model.openingContinuesToUnitA
    }

    /// The legacy path still leads into hand ranks when those are unfinished.
    private var opensBasics: Bool {
        context != .replay && !opensUnitA && model.state.basicsLessonCompleted != true
    }

    private var finishTitle: String {
        if context == .replay { return copy(.returnToLearning) }
        if opensUnitA { return language.text("한 판 따라가기", "Follow a hand") }
        return opensBasics ? language.text("족보 보기", "See the hand ranks") : copy(.beginCourse)
    }

    private func nextButton(_ action: @escaping () -> Void) -> some View {
        withPrevious {
            PrimaryCTAButton(title: language.text("다음", "Next"), action: action)
                .accessibilityIdentifier("firstLesson.next")
        }
    }

    private var comparisonRule: FirstLesson.Rule {
        switch step {
        case .example, .exampleAnswer: .pairOverHighCard
        case .transfer, .transferAnswer: .higherPair
        case .comparison(let i), .comparisonAnswer(let i): requiredComparisons[i + 2].rule
        default: .higherPair
        }
    }

    private var comparisonTitle: String {
        switch comparisonRule {
        case .pairOverHighCard: language.text("어느 쪽이 이길까요?", "Which hand wins?")
        case .higherPair: language.text("두 페어를 비교해요", "Compare two pairs")
        case .trips: language.text("같은 숫자 세 장", "Three of one rank")
        case .straight: language.text("이어지는 숫자 다섯 장", "Five ranks in a row")
        case .flush: language.text("같은 무늬 다섯 장", "Five of one suit")
        }
    }

    /// The first comparison also says which cards count, before anything depends on it.
    private var comparisonQuestion: String {
        guard comparisonRule == .pairOverHighCard else {
            return language.text("이길 것 같은 패를 눌러 고르세요.", "Tap the hand you think wins.")
        }
        return language.text("내 카드 2장과 공용 카드 5장, 7장 중 가장 좋은 5장으로 겨뤄요. 이길 것 같은 패를 눌러 고르세요.",
                             "Your two cards plus the five shared cards make seven, and the best five count. Tap the hand you think wins.")
    }

    private var comparisonRuleText: String {
        switch comparisonRule {
        case .pairOverHighCard:
            let first = language.text("숫자나 글자가 같은 두 장이 페어예요.",
                                      "Two matching numbers or letters make a pair.")
            let second = language.text("페어가 있는 패는 아무것도 없는 패를 이겨요.",
                                       "A pair beats a hand with nothing.")
            return [first, second].joined(separator: dynamicTypeSize.isAccessibilitySize ? " " : "\n")
        case .higherPair:
            return language.text("둘 다 페어이면 높은 페어가 이겨요. A가 가장 높고, K, Q, J, 10, 9부터 2까지 차례로 낮아져요.",
                                 "If both have a pair, the higher pair wins. Ace is high, then K, Q, J, 10, 9 down to 2.")
        case .trips:
            return language.text("같은 숫자 3장이면 트리플이에요. 트리플은 원 페어와 투 페어보다 강해요.",
                                 "Three cards of one rank make three of a kind, or trips. Trips beat one pair and two pair.")
        case .straight:
            return language.text("숫자가 이어지는 5장이면 스트레이트예요. 스트레이트는 트리플보다 강해요.",
                                 "Five consecutive ranks make a straight. A straight beats trips.")
        case .flush:
            return language.text("같은 무늬 5장이면 플러시예요. 플러시는 스트레이트보다 강해요.",
                                 "Five cards of one suit make a flush. A flush beats a straight.")
        }
    }

    /// Side facts kept out of the rule above the question; shown after answering.
    private var comparisonSideFact: String? {
        switch comparisonRule {
        case .pairOverHighCard, .higherPair:
            return nil
        case .trips:
            return language.text("내 카드와 공용 카드를 함께 살펴보세요.",
                                 "Look at your cards with the shared ones.")
        case .straight:
            return language.text("무늬는 달라도 돼요. A는 A·2·3·4·5에서 낮게도 쓰여요.",
                                 "The suits can differ. An ace can also be low in A, 2, 3, 4, 5.")
        case .flush:
            return language.text("숫자가 이어질 필요는 없어요. 7장 중 가장 좋은 5장을 찾아보세요.",
                                 "The ranks don't need to be in a row. Find the best five of your seven cards.")
        }
    }

    private func question(spot: ShowdownSpot) -> some View {
        comparison(spot, revealed: false)
    }

    private func comparison(_ spot: ShowdownSpot, revealed: Bool) -> some View {
        let pair = revealed ? BestFivePair(spot) : nil
        return VStack(alignment: .leading, spacing: GT.Space.related) {
            Text(comparisonTitle)
                .font(GT.title(28)).foregroundStyle(GT.onFelt)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("firstLesson.heading")
            VStack(alignment: .leading, spacing: GT.Space.compact) {
                board(spot.board, comparison: pair)
                if revealed {
                    comparisonReason(spot)
                        .font(GT.semibold(GT.Typography.explanationSize)).foregroundStyle(GT.onFelt)
                        .lineSpacing(GT.Typography.explanationLineSpacing)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("firstLesson.reason")
                } else {
                    Text(comparisonQuestion)
                        .font(GT.body(15)).foregroundStyle(GT.onFeltSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("firstLesson.question")
                }
            }
            .id(Self.comparisonFeedback)
            if revealed { verdict(spot: spot) }
            VStack(spacing: GT.Space.related) {
                if let pair {
                    resultHand(title: copy(.heroCards), hand: pair.first, value: 0,
                               winner: spot.winner)
                    resultHand(title: copy(.villainCards), hand: pair.second, value: 1,
                               winner: spot.winner)
                } else {
                    handButton(title: copy(.heroCards), cards: spot.hero, answer: 0, spot: spot)
                    handButton(title: copy(.villainCards), cards: spot.villain, answer: 1, spot: spot)
                }
            }
            let rule = revealed ? [comparisonRuleText, comparisonSideFact].compactMap { $0 }.joined(separator: " ")
                : comparisonRuleText
            Text(rule)
                .font(GT.body(GT.Typography.explanationSize)).foregroundStyle(GT.onFeltSecondary)
                .lineSpacing(GT.Typography.bodyLineSpacing)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("firstLesson.rule")
        }
    }

    private func board(_ cards: [Card], comparison: BestFivePair?) -> some View {
        let evidence = cards.compactMap { card -> (Card, String)? in
            let learner = comparison?.first.comparisonCards.contains(card) == true
            let opponent = comparison?.second.comparisonCards.contains(card) == true
            switch (learner, opponent) {
            case (true, true): return (card, language.text("비교할 카드 · 양쪽 패", "Comparison card for both hands"))
            case (true, false): return (card, language.text("비교할 카드 · 내 패", "Comparison card for your hand"))
            case (false, true): return (card, language.text("비교할 카드 · 상대 패", "Comparison card for the opponent's hand"))
            case (false, false): return nil
            }
        }
        return VStack(alignment: .center, spacing: 9) {
            Text(copy(.sharedCards))
                .font(GT.semibold(14)).foregroundStyle(GT.onTable)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            CardRow(cards: cards, highlight: evidence.map(\.0),
                    highlightDescriptions: Dictionary(uniqueKeysWithValues: evidence))
        }
        .padding(.vertical, GT.Space.related)
        .frame(maxWidth: .infinity)
        .background { TableFeltSurface() }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("firstLesson.comparisonBoard")
    }

    // MARK: Choosing

    private var comparisonHelp: some View {
        withPrevious {
            SecondaryCTAButton(title: language.text("먼저 설명해 주세요", "Show me first")) {
                transition(to: answerStepForCurrentQuestion, response: .demonstrated)
            }
            .accessibilityIdentifier("firstLesson.help")
        }
    }

    private var answerStepForCurrentQuestion: Step {
        switch step {
        case .example: .exampleAnswer
        case .comparison(let index): .comparisonAnswer(index)
        default: .transferAnswer
        }
    }

    private func handButton(title: String, cards: [Card], answer value: Int, spot: ShowdownSpot) -> some View {
        Button {
            let result = answerStepForCurrentQuestion
            if transition(to: result, response: .choice(value)) {
                AppFeedback.answer(correct: value == spot.winner)
            }
        } label: {
            // Both panels look the same and selectable: an empty radio ring, an outline
            // and a "tap to choose" cue. Neither carries a hint of the answer.
            handLayout(label: HStack(alignment: .firstTextBaseline, spacing: 10) {
                Circle().strokeBorder(GT.ink, lineWidth: 2).frame(width: 24, height: 24)
                    // The ring's centre sits at the middle of the title's capitals.
                    .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 6 }
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    handChoiceLabel(title)
                    Text(language.text("눌러서 고르기", "Tap to choose"))
                        .font(GT.body(13)).foregroundStyle(GT.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }, cards: cards)
                .gtInset(GT.Space.card, firstText: dynamicTypeSize.isAccessibilitySize ? .title(17) : nil).frame(maxWidth: .infinity, minHeight: 76, alignment: .leading)
                .background(GT.surface,
                            in: RoundedRectangle(cornerRadius: GT.Radius.control, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: GT.Radius.control, style: .continuous)
                    .strokeBorder(GT.ink.opacity(0.7), lineWidth: 2))
        }
        .buttonStyle(GTPress())
        .accessibilityIdentifier("firstLesson.choice.\(value)")
        .accessibilityLabel("\(title), \(spoken(cards))")
        .accessibilityHint(copy(.selectWinnerHint))
    }

    private func handChoiceLabel(_ title: String) -> some View {
        Text(title).font(GT.title(17)).foregroundStyle(GT.ink)
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Result

    private static let lessonTop = "first-lesson-top"
    private static let comparisonFeedback = "first-lesson-feedback"

    private func answerContent(spot: ShowdownSpot) -> some View {
        comparison(spot, revealed: true)
    }

    /// The pick carries its verdict: green ✓ when right, red ✗ when wrong, and the
    /// winning hand is marked ✓ 정답 after a miss. Shape and words back the colour.
    private func resultHand(title: String, hand: BestFiveHand, value: Int, winner: Int) -> some View {
        let picked = answer == value
        let wins = winner == value
        let mark: (text: String, spoken: String, band: GradeBand)? =
            showsHelp ? nil : picked ? (copy(.myPick), wins ? copy(.pickCorrect) : copy(.pickWrong), wins ? .spotOn : .off)
                   : (wins ? (copy(.rightAnswer), copy(.rightAnswer), .spotOn) : nil)
        let details = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: GT.Space.compact))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: GT.Space.compact))
        return VStack(alignment: .leading, spacing: GT.Space.compact) {
            handLayout(label: handChoiceLabel(title), cards: hand.hole, highlighted: hand.comparisonCards)
            details {
                Text(hand.name(in: language))
                    .font(GT.body(13)).foregroundStyle(GT.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let mark {
                    Label(mark.text, systemImage: mark.band.glyph)
                        .font(GT.semibold(12)).foregroundStyle(mark.band.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityLabel(mark.spoken)
                }
            }
            let sharedEvidence = hand.board.filter(hand.comparisonCards.contains)
            if !sharedEvidence.isEmpty {
                Text(language.text("공용 카드에서 \(spoken(sharedEvidence))", "From the board, \(spoken(sharedEvidence))"))
                    .font(GT.body(13)).foregroundStyle(GT.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .gtInset(GT.Space.card, firstText: dynamicTypeSize.isAccessibilitySize ? .title(17) : nil)
        .frame(maxWidth: .infinity, minHeight: 76, alignment: .leading)
        .gtCard(radius: GT.Radius.panel, band: mark?.band)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("firstLesson.resultHand.\(value)")
    }

    private func verdict(spot: ShowdownSpot) -> some View {
        let usedHelp = showsHelp
        let correct = isCorrect(spot)
        let band: GradeBand = correct ? .spotOn : .off
        let outcome = { (value: Int) in
            switch value {
            case 0: return language.text("내 카드 쪽이 이겨요", "Your hand wins")
            case 1: return language.text("상대 패가 이겨요", "Opponent wins")
            default: return language.text("무승부", "Tie")
            }
        }
        let headline = usedHelp ? language.text("함께 살펴볼게요", "Let's look together")
            : copy(correct ? .correctTitle : .retryTitle) + " · " + outcome(spot.winner)
        return HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: usedHelp ? "info.circle" : band.glyph)
                .font(GT.semibold(20)).foregroundStyle(usedHelp ? GT.onFeltSecondary : band.ink)
                .accessibilityHidden(true)
            Text(headline)
                .font(GT.title(GT.Typography.resultSize)).foregroundStyle(GT.onFelt)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("firstLesson.verdict")
    }

    @ViewBuilder
    private func comparisonReason(_ spot: ShowdownSpot) -> some View {
        if spot.winner != 2, spot.heroBest != spot.villainBest {
            let winner = spot.winner == 0 ? spot.heroBest : spot.villainBest
            let loser = spot.winner == 0 ? spot.villainBest : spot.heroBest
            Text(language.text(
                "\(KO.subject(DrillTerms.hand(winner, in: .korean))) \(DrillTerms.hand(loser, in: .korean))보다 강해요.",
                "\(DrillTerms.closingAside(DrillTerms.handWithArticle(winner, in: .english, capitalized: true))) beats \(DrillTerms.handWithArticle(loser, in: .english))."))
        } else {
            Text(gradeShowdown(answer: spot.winner, spot: spot, language: language).whyText)
        }
    }

    @ViewBuilder
    private func nextComparisonButton(isTransfer: Bool) -> some View {
        withPrevious {
            if isTransfer {
                PrimaryCTAButton(title: language.text("다음", "Next")) {
                    if case .comparisonAnswer(let i) = step {
                        transition(to: i < comparisons.count - 1 ? .comparison(i + 1) : .actions)
                    } else { transition(to: .comparison(0)) }
                }
                .accessibilityIdentifier("firstLesson.next")
            } else {
                let fullTitle = language.text("다음 비교", "Next comparison")
                let title = dynamicTypeSize.isAccessibilitySize ? language.text("다음", "Next") : fullTitle
                PrimaryCTAButton(title: title) {
                    transition(to: .transfer)
                }
                .accessibilityLabel(fullTitle)
                .accessibilityIdentifier("firstLesson.next")
            }
        }
    }

    // MARK: Shared

    private func handLayout(label: some View, cards: [Card], highlighted: [Card] = []) -> some View {
        let evidence = highlighted.filter(cards.contains)
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 0) {
                label.fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: GT.Space.related)
                CardRow(cards: cards, highlight: evidence)
            }
            VStack(alignment: .leading, spacing: 8) {
                label
                CardRow(cards: cards, highlight: evidence)
            }
        }
    }

    private func spoken(_ cards: [Card]) -> String {
        cards.map { language == .korean ? $0.spokenKorean : $0.description }.joined(separator: ", ")
    }

    /// Seven cards, the five that play outlined (`SevenCardRow`, shared with the
    /// best-five comparison).
    private func sevenCards(hole: [Card], board: [Card], size: CGFloat) -> some View {
        SevenCardRow(hole: hole, board: board, used: bestFiveCards(hole + board), size: size)
    }

    private func sevenCardCaptions(size: CGFloat) -> some View {
        let cardWidth = size * 0.72
        return HStack(spacing: 0) {
            Text(language.text("내 카드", "Yours"))
                .frame(width: 2 * cardWidth + 5, alignment: .center)
            Spacer(minLength: 8)
            Text(language.text("공용 카드", "Shared"))
                .frame(maxWidth: .infinity, alignment: .center)
        }
        .font(GT.semibold(12)).foregroundStyle(GT.onFeltSecondary)
        .frame(width: 7 * cardWidth + 6 * 5 + 8)
        .accessibilityHidden(true)
    }
}
