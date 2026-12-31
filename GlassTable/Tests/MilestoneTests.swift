import SwiftUI
import XCTest
import UserNotifications
import GlassTableEngine
import GlassTableDrills
@testable import GlassTable

final class MilestoneTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    private func finishedSession(_ nodeID: String, concepts: [Concept],
                                 answeredFrom start: Date) -> NodeSessionSnapshot {
        var session = NodeSessionSnapshot(id: "s", nodeID: nodeID, seed: 1,
            scheduledConcepts: concepts.map(\.rawValue), phase: .finished)
        session.answers = concepts.enumerated().map { index, concept in
            NodeGradedAnswer(concept: concept.rawValue, answer: RoundAnswer(
                attemptID: "a\(index)", ordinal: index, band: .spotOn,
                submittedAt: start.addingTimeInterval(Double(index) * 10),
                input: Data([1]), reveal: Data([1])))
        }
        return session
    }

    func testFirstPassOfATrackChallengeIsAMilestoneButARerunIsNot() {
        let boss = Curriculum.tracks[1].challenge!
        let session = finishedSession(boss.id, concepts: [.position, .rfi, .defend],
                                      answeredFrom: start)
        var state = ProgressState()
        state.nodes[boss.id] = NodeRecord(cleared: true, clearedAt: start.addingTimeInterval(10),
                                          attempts: 1)
        XCTAssertEqual(LearningMilestone.reached(in: session, state: state),
                       [.trackFinished(.startingHands)])

        state.nodes[boss.id]?.clearedAt = start.addingTimeInterval(-86_400)
        XCTAssertEqual(LearningMilestone.reached(in: session, state: state), [])
    }

    func testOrdinaryLessonClearIsNotAMilestone() {
        let lesson = Curriculum.units[0].nodes[0]
        let session = finishedSession(lesson.id, concepts: [.showdown], answeredFrom: start)
        var state = ProgressState()
        state.nodes[lesson.id] = NodeRecord(cleared: true, clearedAt: start, attempts: 1)
        XCTAssertEqual(LearningMilestone.reached(in: session, state: state), [])
    }

    func testMasteryReachedInThisSessionCountsOnceAndOlderMasteryDoesNot() {
        let boss = Curriculum.units[0].nodes.last!
        let session = finishedSession(boss.id, concepts: [.showdown, .showdown, .combos],
                                      answeredFrom: start)
        var state = ProgressState()
        state.updateRecord(for: .showdown) { $0.masteredAt = self.start.addingTimeInterval(20) }
        state.updateRecord(for: .combos) { $0.masteredAt = self.start.addingTimeInterval(-60) }
        XCTAssertEqual(LearningMilestone.reached(in: session, state: state),
                       [.skillMastered(.showdown)])
    }

    func testUnfinishedOrUnansweredSessionHasNoMilestone() {
        let boss = Curriculum.units[0].nodes.last!
        var state = ProgressState()
        state.nodes[boss.id] = NodeRecord(cleared: true, clearedAt: start, attempts: 1)
        var session = finishedSession(boss.id, concepts: [.showdown], answeredFrom: start)
        session.phase = .reveal
        XCTAssertEqual(LearningMilestone.reached(in: session, state: state), [])
        session.phase = .finished
        session.answers = []
        XCTAssertEqual(LearningMilestone.reached(in: session, state: state), [])
    }

    func testAUnitBossThatIsNotATrackChallengeIsNotAMilestone() {
        let boss = Curriculum.units[4].nodes.last!
        XCTAssertNil(Curriculum.track(containing: boss))
        let session = finishedSession(boss.id, concepts: [.hitFrequency], answeredFrom: start)
        var state = ProgressState()
        state.nodes[boss.id] = NodeRecord(cleared: true, clearedAt: start, attempts: 1)
        XCTAssertEqual(LearningMilestone.reached(in: session, state: state), [])
    }

    func testTrackMilestoneNamesTheTrackAndItsSkills() {
        let milestone = LearningMilestone.trackFinished(.startingHands)
        XCTAssertEqual(milestone.title(in: .english), LearningTrack.ID.startingHands.title(in: .english))
        XCTAssertEqual(milestone.detail(in: .english), "Passed a 2-skill mixed check")
    }

    func testAFinishedUnitNamesItsPlaceOnThePathAndItsLessons() {
        for (index, unit) in LearnPathUnit.path.enumerated() {
            let milestone = LearningMilestone.unitFinished(unit)
            XCTAssertEqual(milestone.kind(in: .english), "Unit \(index + 1) finished")
            XCTAssertEqual(milestone.kind(in: .korean), "\(index + 1)단원 완료")
            XCTAssertEqual(milestone.title(in: .korean), unit.title(in: .korean))
            XCTAssertEqual(milestone.detail(in: .english), "\(unit.lessons.count) lessons done")
        }
        XCTAssertNil(LearnPathUnit.table(.milestone).pathNumber)
    }

    func testEveryUnitOfThePathHasItsOwnCardFromAceToAce() {
        let cards = (1...LearnPathUnit.path.count).map(MilestoneCardView.card(forUnit:))
        XCTAssertEqual(Set(cards.map(\.description)).count, cards.count)
        XCTAssertEqual(cards.map(\.rank), [14] + Array(2...14))
    }

    @MainActor
    func testRatingIsAskedOncePerVersionOnlyAfterAMilestoneAndNeverInUITests() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "MilestoneTests-\(UUID())"))
        func moment(_ version: String, environment: [String: String] = [:]) -> RatingMoment {
            RatingMoment(version: version, defaults: defaults, environment: environment)
        }
        let underTest = moment("1.0", environment: ["GT_TEST_STORE_ID": UUID().uuidString])
        underTest.reached()
        XCTAssertFalse(underTest.isDue)

        let first = moment("1.0")
        XCTAssertFalse(first.take(), "a launch never asks")
        first.reached()
        XCTAssertTrue(first.isDue)
        XCTAssertTrue(first.take())
        XCTAssertFalse(first.take())
        first.reached()
        XCTAssertFalse(first.isDue, "this version already asked")

        let next = moment("1.1")
        next.reached()
        XCTAssertTrue(next.isDue)
    }

    @MainActor
    func testRatingBecomesDueWithTheSecondQuickGamePlayedToItsEnd() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "MilestoneTests-\(UUID())"))
        let moment = RatingMoment(version: "1.0", defaults: defaults, environment: [:])
        let first = try quickGame("completed"), second = try quickGame("completed")
        let lost = try quickGame("learnerBusted"), left = try quickGame("endedEarly")

        moment.finished(quickGames: [first], newerThan: nil)
        XCTAssertFalse(moment.isDue, "one game may be a trial")
        moment.finished(quickGames: [first, lost], newerThan: first.id)
        moment.finished(quickGames: [first, left], newerThan: first.id)
        XCTAssertFalse(moment.isDue)
        moment.finished(quickGames: [first, second], newerThan: second.id)
        XCTAssertFalse(moment.isDue, "nothing ended in this visit")
        moment.finished(quickGames: [first, second], newerThan: first.id)
        XCTAssertTrue(moment.isDue)
    }

    private func quickGame(_ endReason: String) throws -> QuickPlaySession {
        let table = PracticeTableState(seed: 7, styles: [.tag], startingStack: 200, handLimit: 10)
        let data = try JSONEncoder().encode(QuickPlaySession(table: table))
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        object["endReason"] = endReason
        return try JSONDecoder().decode(QuickPlaySession.self, from: JSONSerialization.data(withJSONObject: object))
    }

    @MainActor
    func testSharedPicturesAreDrawnInBothLanguages() throws {
        let day = try XCTUnwrap(DayKey(raw: "2026-12-28"))
        for language in LearningLanguage.allCases {
            let path = LearnPathUnit.path.map { $0 == .unitA }
            let unit = try XCTUnwrap(SharePicture.render(MilestoneCardView(
                milestone: .unitFinished(.unitA), date: start, path: path, language: language)))
            let hand = try XCTUnwrap(SharePicture.render(DailyHandCardView(
                spot: DailyHand.spot(for: day), dateText: "Dec 28", language: language)))
            for picture in [unit, hand] {
                XCTAssertEqual(picture.size.width, 360, accuracy: 0.5)
                XCTAssertLessThan(picture.size.height, 480)
            }
        }
    }

    /// A receiver gets the link or picture itself, never an item provider around it.
    /// A renamed app icon would leave the place beside the link empty.
    @MainActor func testShareSheetGetsTheLinkAndThePictureThemselves() {
        let sheet = UIActivityViewController(activityItems: [""], applicationActivities: nil)
        let link = SharedItem(link: StoreLink.app)
        XCTAssertEqual(link.activityViewControllerPlaceholderItem(sheet) as? URL, StoreLink.app)
        XCTAssertEqual(link.activityViewController(sheet, itemForActivityType: .copyToPasteboard) as? URL, StoreLink.app)
        XCTAssertEqual(link.activityViewControllerLinkMetadata(sheet)?.title, "Glass Table")
        XCTAssertNotNil(link.activityViewControllerLinkMetadata(sheet)?.iconProvider)

        let drawn = UIImage(systemName: "suit.spade.fill")!
        let picture = SharedItem(picture: drawn, title: "The basics")
        XCTAssertIdentical(picture.activityViewControllerPlaceholderItem(sheet) as? UIImage, drawn)
        XCTAssertIdentical(picture.activityViewController(sheet, itemForActivityType: .message) as? UIImage, drawn)
        XCTAssertEqual(picture.activityViewControllerLinkMetadata(sheet)?.title, "The basics")
        XCTAssertNotNil(picture.activityViewControllerLinkMetadata(sheet)?.imageProvider)
    }

    /// A message goes along with a link or picture, a file goes alone.
    @MainActor func testShareButtonsHandOverTheItemAndItsMessage() {
        let sheet = UIActivityViewController(activityItems: [""], applicationActivities: nil)
        let drawn = UIImage(systemName: "suit.spade.fill")!
        let link = ShareButton(app: StoreLink.app, message: "Learn Hold'em") { EmptyView() }.items()
        XCTAssertEqual((link.first as? SharedItem)?.activityViewControllerPlaceholderItem(sheet) as? URL, StoreLink.app)
        XCTAssertEqual(link.dropFirst().map { $0 as? String }, ["Learn Hold'em"])

        let picture = ShareButton(picture: drawn, title: "The basics", message: "I'm learning") { EmptyView() }.items()
        XCTAssertIdentical((picture.first as? SharedItem)?.activityViewControllerPlaceholderItem(sheet) as? UIImage, drawn)
        XCTAssertEqual(picture.dropFirst().map { $0 as? String }, ["I'm learning"])

        let file = URL(fileURLWithPath: "/progression.json")
        XCTAssertEqual(ShareButton(file: file) { EmptyView() }.items() as? [URL], [file])
    }

    func testStoreLinksCarryNoTrackingAndNoCountry() {
        XCTAssertEqual(StoreLink.app.absoluteString, "https://apps.apple.com/app/id6818035006")
        XCTAssertEqual(StoreLink.review.query, "action=write-review")
    }

    func testFeedbackMailHasItsSubjectInTheAppsLanguage() throws {
        for (language, subject) in [(LearningLanguage.korean, "Glass Table 피드백"), (.english, "Glass Table feedback")] {
            let mail = try XCTUnwrap(URLComponents(url: SettingsView.feedbackURL(in: language), resolvingAgainstBaseURL: false))
            XCTAssertEqual(mail.queryItems, [URLQueryItem(name: "subject", value: subject)])
        }
    }

    func testReminderRepeatsDailyAtTheChosenTimeInEitherLanguage() throws {
        let korean = DailyReminder.request(minutes: 7 * 60 + 30, language: .korean)
        XCTAssertEqual(korean.identifier, DailyReminder.identifier)
        let trigger = try XCTUnwrap(korean.trigger as? UNCalendarNotificationTrigger)
        XCTAssertTrue(trigger.repeats)
        XCTAssertEqual(trigger.dateComponents.hour, 7)
        XCTAssertEqual(trigger.dateComponents.minute, 30)
        XCTAssertNil(trigger.dateComponents.day)
        XCTAssertTrue(korean.content.body.contains("테이블"))
        let english = DailyReminder.request(minutes: DailyReminder.defaultMinutes, language: .english)
        XCTAssertEqual(english.content.body, "Your table is ready. A few minutes is plenty.")
        XCTAssertEqual((english.trigger as? UNCalendarNotificationTrigger)?.dateComponents.hour, 20)
    }
}
