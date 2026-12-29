// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import Foundation
import Observation
import GlassTableDrills

/// Something the learner did, read from saved progress: a unit of the path finished, a
/// track's challenge passed for the first time, or a skill mastered. It never describes
/// chips or accuracy.
enum LearningMilestone: Equatable, Hashable {
    case unitFinished(LearnPathUnit)
    case trackFinished(LearningTrack.ID)
    case skillMastered(Concept)

    /// Milestones reached inside a finished lesson. The session's first answer marks its
    /// start, so a rerun of a passed challenge, or mastery from an earlier day, is not one.
    static func reached(in session: NodeSessionSnapshot,
                        state: ProgressState) -> [LearningMilestone] {
        guard session.phase == .finished,
              let start = session.answers.map(\.answer.submittedAt).min()
        else { return [] }
        var result: [LearningMilestone] = []
        if let track = Curriculum.tracks.first(where: { $0.challenge?.id == session.nodeID }),
           let clearedAt = state.nodes[session.nodeID]?.clearedAt, clearedAt >= start {
            result.append(.trackFinished(track.id))
        }
        var seen = Set<Concept>()
        for raw in session.scheduledConcepts {
            guard let concept = Concept(rawValue: raw), seen.insert(concept).inserted,
                  let masteredAt = state.record(for: concept).masteredAt,
                  masteredAt >= start else { continue }
            result.append(.skillMastered(concept))
        }
        return result
    }

    func kind(in language: LearningLanguage) -> String {
        switch self {
        case let .unitFinished(unit):
            language.text("\(unit.pathNumber ?? 1)단원 완료", "Unit \(unit.pathNumber ?? 1) finished")
        case .trackFinished: language.text("트랙 완료", "Track finished")
        case .skillMastered: language.text("숙달 단계", "Mastered in the app")
        }
    }

    func title(in language: LearningLanguage) -> String {
        switch self {
        case let .unitFinished(unit): unit.title(in: language)
        case let .trackFinished(id): id.title(in: language)
        case let .skillMastered(concept): ConceptIntroduction.make(concept, language: language).title
        }
    }

    func detail(in language: LearningLanguage) -> String {
        switch self {
        case let .unitFinished(unit):
            return language.text("레슨 \(unit.lessons.count)개를 마쳤어요", "\(unit.lessons.count) lessons done")
        case let .trackFinished(id):
            let count = Curriculum.tracks.first { $0.id == id }?.concepts.count ?? 0
            return language.text("개념 \(count)개 섞어 풀기를 통과했어요.",
                                 "Passed a mixed check of \(count) skills.")
        case .skillMastered:
            return language.text("섞어 풀기에서 목표를 달성했어요.",
                                 "On target in a mixed check.")
        }
    }
}

/// The App Store rating request: at most once per app version, and never under UI tests,
/// where a system dialog would block the run.
enum RatingPrompt {
    static let storageKey = "rating.requestedVersion"

    static var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
    }

    static func allows(version: String, defaults: UserDefaults = .standard,
                       environment: [String: String] = ProcessInfo.processInfo.environment) -> Bool {
        guard defaults.string(forKey: storageKey) != version else { return false }
        #if DEBUG
        if environment["GT_TEST_STORE_ID"] != nil { return false }
        #endif
        return true
    }

    static func markRequested(version: String, defaults: UserDefaults = .standard) {
        defaults.set(version, forKey: storageKey)
    }
}

/// D89: a finished unit, or a second full quick game, makes the rating request due. The
/// next quiet home screen asks, so it never covers a lesson, a hand or a result. Kept in
/// memory only: closing the app drops it, and a launch never starts with a request.
@MainActor @Observable
final class RatingMoment {
    private(set) var isDue = false
    @ObservationIgnored private let version: String
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let environment: [String: String]

    init(version: String = RatingPrompt.appVersion, defaults: UserDefaults = .standard,
         environment: [String: String] = ProcessInfo.processInfo.environment) {
        self.version = version
        self.defaults = defaults
        self.environment = environment
    }

    func reached() {
        isDue = RatingPrompt.allows(version: version, defaults: defaults, environment: environment)
    }

    /// One quick game may be a trial; a second one played to its end is a choice.
    func finished(quickGames: [QuickPlaySession], newerThan last: String?) {
        let completed = quickGames.filter { $0.endReason == .completed }
        if completed.count >= 2, completed.last?.id != last { reached() }
    }

    /// True once for each due request, which then counts for this version.
    func take() -> Bool {
        guard isDue else { return false }
        isDue = false
        RatingPrompt.markRequested(version: version, defaults: defaults)
        return true
    }
}

/// The app's page on the App Store, without a country or any tracking parameter.
enum StoreLink {
    static let app = URL(string: "https://apps.apple.com/app/id6818035006")!
    static let review = URL(string: "https://apps.apple.com/app/id6818035006?action=write-review")!
}
