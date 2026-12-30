import XCTest
import GlassTableDrills
import GlassTableEngine
@testable import GlassTable

@MainActor
final class ProgressionModelTests: XCTestCase {
    private var dir: URL!
    private var store: ProgressionStore!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("gt-model-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        store = ProgressionStore(url: dir.appendingPathComponent("progression.json"))
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: dir)
    }

    func testFreePlayQuestResumesAndCountsAnAnswerOnlyOnce() throws {
        let model = ProgressionModel(store: store)
        XCTAssertTrue(try model.startTable(seed: 97, styles: [.station], expectedEpoch: model.epoch))
        let first = try XCTUnwrap(model.state.tableState)
        XCTAssertTrue(model.joinFreePlayQuest(handID: first.handID, expectedEpoch: model.epoch))
        let joinedRevision = model.state.revision
        XCTAssertTrue(model.joinFreePlayQuest(handID: first.handID, expectedEpoch: model.epoch))
        XCTAssertEqual(model.state.revision, joinedRevision)
        XCTAssertFalse(model.resolveFreePlayQuest(1, handID: first.handID, expectedEpoch: model.epoch))

        for index in 0..<16 {
            let current = try XCTUnwrap(model.state.tableState)
            if current.review != nil { break }
            let action: PracticeAction = current.legalActions.contains(.check) ? .check : .call
            XCTAssertTrue(try model.applyTableAction(action, actionID: "quest-\(index)",
                                                    handID: first.handID, expectedEpoch: model.epoch))
        }
        let settled = try XCTUnwrap(model.state.tableState)
        let question = try XCTUnwrap(FreePlayQuestQuestion(settled))
        let answer = question.hand.category
        XCTAssertTrue(model.resolveFreePlayQuest(answer, handID: first.handID, expectedEpoch: model.epoch))
        XCTAssertEqual(model.state.freePlayQuest?.correct, 1)
        XCTAssertEqual(model.state.tableState, settled)
        let acceptedRevision = model.state.revision
        XCTAssertTrue(model.resolveFreePlayQuest(answer, handID: first.handID, expectedEpoch: model.epoch))
        XCTAssertFalse(model.resolveFreePlayQuest(nil, handID: first.handID, expectedEpoch: model.epoch))
        XCTAssertEqual(model.state.revision, acceptedRevision)

        let reopened = ProgressionModel(store: store)
        XCTAssertEqual(reopened.state.freePlayQuest, model.state.freePlayQuest)
        XCTAssertEqual(reopened.state.tableState, settled)
        XCTAssertTrue(try reopened.nextTableHand(handID: "quest-next", after: first.handID, expectedEpoch: reopened.epoch))
        let next = try XCTUnwrap(reopened.state.tableState)
        XCTAssertEqual(next.handNumber, 1)
        XCTAssertEqual(reopened.state.freePlayQuest?.correct, 1)
        XCTAssertNil(reopened.state.freePlayQuest?.response)
        XCTAssertFalse(reopened.resolveFreePlayQuest(answer, handID: first.handID, expectedEpoch: reopened.epoch))
        XCTAssertFalse(try reopened.nextTableHand(handID: "quest-duplicate", after: first.handID,
                                                   expectedEpoch: reopened.epoch))
        XCTAssertEqual(reopened.state.tableState, next)
        XCTAssertTrue(reopened.endTable(handID: next.handID, expectedEpoch: reopened.epoch))
        XCTAssertNil(reopened.state.freePlayQuest)
    }

    func testFailedImplicitQuestSkipIsOnlyCommittedByALiveReviewRequest() throws {
        let model = ProgressionModel(store: store)
        XCTAssertTrue(try model.startTable(seed: 97, styles: [.tag], startingStack: 40, handLimit: 10,
                                           expectedEpoch: model.epoch))
        let first = try XCTUnwrap(model.state.tableState)
        XCTAssertTrue(model.joinFreePlayQuest(handID: first.handID, expectedEpoch: model.epoch))
        for index in 0..<16 {
            let current = try XCTUnwrap(model.state.tableState)
            if current.review != nil { break }
            let action: PracticeAction = current.legalActions.contains(.check) ? .check : .call
            XCTAssertTrue(try model.applyTableAction(action, actionID: "review-\(index)",
                                                    handID: first.handID, expectedEpoch: model.epoch))
        }
        let before = model.state
        XCTAssertTrue(model.freePlayQuestAwaitsAnswer(handID: first.handID))
        XCTAssertTrue(model.prepareFreePlayReview(handID: "earlier-hand", expectedEpoch: model.epoch))
        XCTAssertFalse(model.prepareFreePlayReview(handID: first.handID, expectedEpoch: UUID()))
        XCTAssertEqual(model.state, before)

        let files = FileManager.default
        try files.setAttributes([.immutable: true], ofItemAtPath: store.url.path)
        defer { try? files.setAttributes([.immutable: false], ofItemAtPath: store.url.path) }
        XCTAssertFalse(model.prepareFreePlayReview(handID: first.handID, expectedEpoch: model.epoch))
        XCTAssertNotNil(model.saveError)
        XCTAssertEqual(model.state, before)

        try files.setAttributes([.immutable: false], ofItemAtPath: store.url.path)
        model.retrySave()
        XCTAssertNil(model.saveError)
        XCTAssertEqual(model.state, before)
        XCTAssertEqual(ProgressionModel(store: store).state, before)

        XCTAssertTrue(model.prepareFreePlayReview(handID: first.handID, expectedEpoch: model.epoch))
        let response = try XCTUnwrap(model.state.freePlayQuest?.response)
        XCTAssertEqual(response.handID, first.handID)
        XCTAssertNil(response.category)
        XCTAssertEqual(model.state.freePlayQuest?.correct, 0)
        XCTAssertEqual(model.state.quickPlaySessions, before.quickPlaySessions)
        XCTAssertEqual(model.state.tableState, before.tableState)
    }

    func testPairLessonPreservesTheOpenLegacySessionAndResumesItsReveal() throws {
        let model = ProgressionModel(store: store)
        let legacyNode = try XCTUnwrap(Curriculum.node(id: "u1-showdown"))
        XCTAssertTrue(model.beginNodeSession(legacyNode, seed: 31, expectedEpoch: model.epoch))
        let legacy = model.state
        XCTAssertTrue(model.beginPairLesson(seed: 42, expectedEpoch: model.epoch))
        let example = try XCTUnwrap(model.state.pairLesson)
        XCTAssertEqual(example.phase, .example)
        XCTAssertTrue(model.applyPairLesson(.advance, from: example, expectedEpoch: model.epoch))

        let guided = try XCTUnwrap(model.state.pairLesson)
        let question = try XCTUnwrap(guided.currentQuestion)
        XCTAssertFalse(model.applyPairLesson(.advance, from: example, expectedEpoch: model.epoch))
        XCTAssertTrue(model.applyPairLesson(.select(question.winner), from: guided, expectedEpoch: model.epoch))
        let selected = try XCTUnwrap(model.state.pairLesson)
        let restored = ProgressionModel(store: store)
        XCTAssertEqual(restored.state.pairLesson, selected)
        XCTAssertTrue(restored.applyPairLesson(.submit, from: selected, expectedEpoch: restored.epoch))
        XCTAssertFalse(restored.applyPairLesson(.submit, from: selected, expectedEpoch: restored.epoch))

        let after = ProgressionModel(store: store).state
        XCTAssertEqual(after.pairLesson?.currentQuestion, question)
        XCTAssertEqual(after.pairLesson?.revealed, true)
        XCTAssertEqual(after.activeNodeSession, legacy.activeNodeSession)
        XCTAssertEqual(after.activeReviewSession, legacy.activeReviewSession)
        XCTAssertEqual(after.nodes, legacy.nodes)
        XCTAssertEqual(after.concepts, legacy.concepts)
        XCTAssertEqual(after.answers, legacy.answers)
        XCTAssertEqual(after.lastNodeID, legacy.lastNodeID)
    }

    func testPairLessonSaveFailureKeepsSelectionAndRetryPublishesOnce() throws {
        let model = ProgressionModel(store: store)
        XCTAssertTrue(model.beginPairLesson(seed: 19, expectedEpoch: model.epoch))
        let initial = try XCTUnwrap(model.state.pairLesson)
        XCTAssertTrue(model.applyPairLesson(.advance, from: initial, expectedEpoch: model.epoch))
        let question = try XCTUnwrap(model.state.pairLesson)
        XCTAssertTrue(model.applyPairLesson(.select(.learner), from: question, expectedEpoch: model.epoch))
        let selected = try XCTUnwrap(model.state.pairLesson)
        let previousState = model.state
        let previousBytes = try Data(contentsOf: store.url)
        try FileManager.default.removeItem(at: store.url)
        try FileManager.default.createDirectory(at: store.url, withIntermediateDirectories: false)

        XCTAssertFalse(model.applyPairLesson(.submit, from: selected, expectedEpoch: model.epoch))
        XCTAssertNotNil(model.saveError)
        XCTAssertEqual(model.state, previousState)
        XCTAssertFalse(model.applyPairLesson(.select(.opponent), from: selected, expectedEpoch: model.epoch))

        try FileManager.default.removeItem(at: store.url)
        try previousBytes.write(to: store.url)
        model.retrySave()
        XCTAssertNil(model.saveError)
        XCTAssertEqual(model.state.revision, previousState.revision + 1)
        XCTAssertEqual(model.state.pairLesson?.selection, .learner)
        XCTAssertEqual(model.state.pairLesson?.revealed, true)
        XCTAssertEqual(ProgressionModel(store: store).state, model.state)
        XCTAssertFalse(model.applyPairLesson(.submit, from: selected, expectedEpoch: model.epoch))
    }

    func testPairLessonRejectsOldEpochAndReusesACompletedOpeningExample() throws {
        let model = ProgressionModel(store: store)
        prepareFinishedOpening(model)
        XCTAssertTrue(model.completeFirstLesson(expectedEpoch: model.epoch))
        XCTAssertTrue(model.beginPairLesson(seed: 42, expectedEpoch: model.epoch))
        let initial = try XCTUnwrap(model.state.pairLesson)
        XCTAssertEqual(initial.phase, .guided)
        XCTAssertEqual(initial.completedActivities, 1)

        let oldEpoch = model.epoch
        try model.resetProgress()
        XCTAssertTrue(model.beginPairLesson(seed: 42, expectedEpoch: model.epoch))
        XCTAssertFalse(model.applyPairLesson(.select(.learner), from: initial, expectedEpoch: oldEpoch))
        XCTAssertEqual(model.state.pairLesson?.phase, .example)
    }

    func testPairLessonCompletionFollowUpsAndUnitBCommitTogetherAcrossSaveFailure() throws {
        let model = ProgressionModel(store: store)
        var legacy = model.state
        legacy.updateRecord(for: .showdown) {
            $0.total = 1
            $0.correct = 1
            $0.review = ReviewState(stability: 4, difficulty: 4, lastReview: .distantPast,
                                    due: .distantPast, reps: 1)
        }
        try store.save(legacy)
        let lessonModel = ProgressionModel(store: store)
        XCTAssertTrue(lessonModel.beginReviewSession(seed: 21, expectedEpoch: lessonModel.epoch))
        let legacyReview = try XCTUnwrap(lessonModel.state.activeReviewSession)
        XCTAssertTrue(lessonModel.beginUnitBDemo(at: .pairComparison, expectedEpoch: lessonModel.epoch))
        let unitBeforePass = try XCTUnwrap(lessonModel.state.unitB)
        XCTAssertEqual(unitBeforePass.phase, .pairLesson)
        XCTAssertFalse(lessonModel.applyUnitB(.completePairLesson(bestFirstRight: 8),
                                              from: unitBeforePass, expectedEpoch: lessonModel.epoch))
        XCTAssertTrue(lessonModel.beginPairLesson(seed: 42, expectedEpoch: lessonModel.epoch))

        // Arrive at the final reveal. Finishing the lesson is the single write
        // that also opens the fresh hand and assigns the due date.
        var lesson = try XCTUnwrap(lessonModel.state.pairLesson)
        while lesson.phase != .solo || lesson.soloNumber < 8 || !lesson.revealed {
            let action: PairLessonAction
            if lesson.phase == .example || lesson.revealed {
                action = .advance
            } else if lesson.phase == .solo && lesson.soloNumber == 1 && !lesson.currentHelpUsed {
                action = .hint
            } else if lesson.selection == nil {
                action = .select(try XCTUnwrap(lesson.currentQuestion).winner)
            } else {
                action = .submit
            }
            guard lessonModel.applyPairLesson(action, from: lesson, expectedEpoch: lessonModel.epoch) else {
                return XCTFail("Failed to advance the pilot with \(action)")
            }
            lesson = try XCTUnwrap(lessonModel.state.pairLesson)
        }
        XCTAssertNil(lessonModel.state.pairLessonFollowUp)
        XCTAssertTrue(lesson.passed)
        XCTAssertNil(lesson.bestFirstRight)
        XCTAssertEqual(lessonModel.state.unitB, unitBeforePass)
        let completionDate = Date(timeIntervalSince1970: 1_790_000_000)
        let nextLocalDay = try XCTUnwrap(Calendar.current.date(byAdding: .day, value: 1, to: completionDate))
        let source = try Data(contentsOf: store.url)
        try FileManager.default.removeItem(at: store.url)
        try FileManager.default.createDirectory(at: store.url, withIntermediateDirectories: false)
        let epoch = lessonModel.epoch
        XCTAssertFalse(lessonModel.applyPairLesson(.advance, from: lesson, expectedEpoch: epoch,
                                                 now: completionDate))
        XCTAssertNotNil(lessonModel.saveError)
        XCTAssertEqual(lessonModel.state.pairLesson, lesson)
        XCTAssertNil(lessonModel.state.pairLessonFollowUp)
        XCTAssertEqual(lessonModel.state.unitB, unitBeforePass)

        try FileManager.default.removeItem(at: store.url)
        try source.write(to: store.url)
        lessonModel.retrySave()
        XCTAssertNil(lessonModel.saveError)
        let restored = ProgressionModel(store: store)
        let finished = try XCTUnwrap(restored.state.pairLesson)
        let followUp = try XCTUnwrap(restored.state.pairLessonFollowUp)
        XCTAssertEqual(finished.phase, .finished)
        XCTAssertEqual(finished.firstRight, 7)
        XCTAssertTrue(finished.passed)
        XCTAssertEqual(restored.state.unitB?.lesson, .twoPair)
        XCTAssertEqual(restored.state.unitB?.pairBestFirstRight, 7)
        XCTAssertFalse(restored.applyUnitB(.completePairLesson(bestFirstRight: 7),
                                            from: unitBeforePass, expectedEpoch: restored.epoch))
        XCTAssertEqual(restored.state.activeReviewSession, legacyReview)
        XCTAssertEqual(restored.state.concepts, legacy.concepts)
        XCTAssertEqual(followUp.reviewDueDay, PairLessonFollowUpProgress.localDay(at: nextLocalDay))
        XCTAssertFalse(restored.applyPairLesson(.advance, from: lesson, expectedEpoch: restored.epoch,
                                               now: nextLocalDay))
        XCTAssertFalse(restored.applyPairLessonFollowUp(.select(.learner), to: .review,
                       from: followUp, expectedEpoch: restored.epoch, now: completionDate))
        XCTAssertTrue(restored.applyPairLessonFollowUp(.select(.learner), to: .review,
                      from: followUp, expectedEpoch: restored.epoch, now: nextLocalDay))
        let resumed = ProgressionModel(store: store)
        let draft = try XCTUnwrap(resumed.state.pairLessonFollowUp)
        XCTAssertEqual(draft.attempt(for: .review)?.selection, .learner)
        XCTAssertEqual(draft.attempt(for: .review)?.question, followUp.attempt(for: .review)?.question)
        XCTAssertEqual(draft.attempt(for: .fresh), followUp.attempt(for: .fresh))
        XCTAssertTrue(resumed.applyPairLessonFollowUp(.submit, to: .review, from: draft,
                                                     expectedEpoch: resumed.epoch, now: completionDate))
        let reveal = try XCTUnwrap(ProgressionModel(store: store).state.pairLessonFollowUp)
        XCTAssertEqual(reveal.attempt(for: .review)?.revealed, true)
        XCTAssertEqual(resumed.state.pairLesson, finished)
        XCTAssertEqual(resumed.state.activeReviewSession, legacyReview)
        let staleEpoch = resumed.epoch
        try resumed.resetProgress()
        XCTAssertFalse(resumed.applyPairLessonFollowUp(.advance, to: .review, from: reveal,
                                                      expectedEpoch: staleEpoch, now: nextLocalDay))
        XCTAssertNil(resumed.state.pairLessonFollowUp)
    }

    func testPreviouslyPassedPairUnlocksB3WithoutReplacingReplayOrReview() throws {
        let setup = ProgressionModel(store: store)
        XCTAssertTrue(setup.beginUnitBDemo(at: .twoPair, expectedEpoch: setup.epoch))
        var saved = setup.state
        saved.unitB = nil
        var pair = try XCTUnwrap(saved.pairLesson)
        saved.pairLessonFollowUp = .recordingCompletion(of: pair, previous: nil, at: Date())
        XCTAssertTrue(pair.restart(seed: 1))
        saved.pairLesson = pair
        try store.save(saved)

        let model = ProgressionModel(store: store)
        XCTAssertTrue(model.beginUnitBDemo(at: .pairComparison, expectedEpoch: model.epoch))
        let waiting = try XCTUnwrap(model.state.unitB)
        XCTAssertFalse(model.applyUnitB(.completePairLesson(bestFirstRight: 7),
                                        from: waiting, expectedEpoch: model.epoch))
        XCTAssertTrue(model.applyUnitB(.completePairLesson(bestFirstRight: 8),
                                       from: waiting, expectedEpoch: model.epoch))
        XCTAssertEqual(model.state.pairLesson, pair)
        XCTAssertEqual(model.state.pairLessonFollowUp, saved.pairLessonFollowUp)
        XCTAssertEqual(ProgressionModel(store: store).state.unitB?.lesson, .twoPair)
    }

    func testReplacingFinishedQuestionsRetriesTheWholeSetWithoutLosingThePreviousResult() throws {
        var unit = UnitAProgress()
        for _ in 0..<20 where unit.lesson == .privateCards {
            if let activity = unit.activity, activity.kind != .example, !unit.revealed {
                XCTAssertTrue(unit.apply(.select(0)))
                XCTAssertTrue(unit.apply(.submit))
            } else {
                XCTAssertTrue(unit.apply(.advance))
            }
        }
        let scope = CourseReviewScope.lesson(.privateCards)
        var state = ProgressState()
        state.unitA = unit
        let skills = CourseReviewSession.eligibleSkills(in: state, scope: scope)
        var finished = try XCTUnwrap(CourseReviewSession(scope: scope, eligibleSkills: skills, seed: 1))
        while finished.phase != .finished {
            if let activity = finished.activity, !finished.revealed {
                XCTAssertTrue(finished.apply(.select(try XCTUnwrap(activity.correctChoice))))
                XCTAssertTrue(finished.apply(.submit))
            }
            XCTAssertTrue(finished.apply(.advance))
        }
        state.courseReview = finished
        try store.save(state)
        let model = ProgressionModel(store: store)
        XCTAssertTrue(model.beginCourseReview(scope, expectedEpoch: model.epoch))
        XCTAssertEqual(model.state.courseReview, finished)

        try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: store.url.path)
        defer { try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: store.url.path) }
        XCTAssertFalse(model.beginCourseReview(scope, expectedEpoch: model.epoch,
                                               replacingFinished: true, seed: 2))
        XCTAssertNotNil(model.saveError)
        XCTAssertEqual(model.state.courseReview, finished)
        try FileManager.default.setAttributes([.immutable: false], ofItemAtPath: store.url.path)
        model.retrySave()
        let replacement = try XCTUnwrap(model.state.courseReview)
        XCTAssertNil(model.saveError)
        XCTAssertEqual(replacement.scope, scope)
        XCTAssertEqual(replacement.seed, 2)
        XCTAssertEqual(replacement.phase, .question)
        XCTAssertEqual(ProgressionModel(store: store).state.courseReview, replacement)
    }

    func testSchemaFourteenReviewCorrectionResumesThroughTheAppModel() throws {
        var progress = TableCourseProgress(unit: .allIns)
        while progress.phase != .finished {
            if let choice = progress.activity?.correctChoice {
                XCTAssertTrue(progress.apply(.select(choice)))
                XCTAssertTrue(progress.apply(.submit))
            }
            XCTAssertTrue(progress.apply(.advance))
        }
        var review = try XCTUnwrap(CourseReviewSession(scope: .tableUnit(.allIns),
                                                      eligibleSkills: [.d7, .d8], seed: 91))
        let first = try XCTUnwrap(review.activity)
        let right = try XCTUnwrap(first.correctChoice)
        XCTAssertTrue(review.apply(.select((right + 1) % first.choices(in: .english).count)))
        XCTAssertTrue(review.apply(.submit))
        XCTAssertTrue(review.apply(.advance))
        XCTAssertTrue(review.apply(.select(try XCTUnwrap(review.activity?.correctChoice))))
        XCTAssertTrue(review.apply(.submit))
        XCTAssertTrue(review.apply(.advance))
        XCTAssertTrue(review.apply(.select(right)))
        let state = ProgressState(courseReview: review, tableCourse: ["allIns": progress])
        var old = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(state)) as? [String: Any])
        var units = try XCTUnwrap(old["tableCourse"] as? [String: [String: Any]])
        units["allIns"]?["contentVersion"] = 1
        old["schemaVersion"] = 14
        old["tableCourse"] = units
        let oldBytes = try JSONSerialization.data(withJSONObject: old)
        try oldBytes.write(to: store.url)

        let app = ProgressionModel(store: store)
        XCTAssertNil(app.unreadable)
        XCTAssertFalse(app.beginCourseReview(.spacedMastery, expectedEpoch: app.epoch))
        XCTAssertTrue(app.beginCourseReview(.tableUnit(.allIns), expectedEpoch: app.epoch))
        let restored = try XCTUnwrap(app.state.courseReview)
        XCTAssertEqual(restored.activity, first)
        XCTAssertEqual(restored.selection, right)
        XCTAssertEqual(restored.firstRight, 1)
        XCTAssertTrue(app.applyCourseReview(.submit, from: restored, expectedEpoch: app.epoch))
        let reloaded = ProgressionModel(store: store)
        XCTAssertEqual(reloaded.state.courseReview?.answeredCorrectly, true)
        XCTAssertEqual(reloaded.state.courseReview?.firstRight, 1)
        XCTAssertEqual(reloaded.state.courseReview?.retryRight, 1)
    }

    func testOptionalReviewCommitsOnlyItsSnapshotAndPreservesDueWork() throws {
        let setup = ProgressionModel(store: store)
        XCTAssertFalse(setup.beginCourseReview(.all, expectedEpoch: setup.epoch, seed: 42))
        XCTAssertTrue(setup.beginUnitBDemo(at: .twoPair, expectedEpoch: setup.epoch))
        var saved = setup.state
        saved.unitA = UnitAProgress()
        saved.pairLessonFollowUp = .recordingCompletion(
            of: try XCTUnwrap(saved.pairLesson), previous: nil, at: Date())
        saved.updateRecord(for: .showdown) {
            $0.total = 1
            $0.correct = 1
            $0.review = ReviewState(stability: 4, difficulty: 4, lastReview: .distantPast,
                                    due: .distantPast, reps: 1)
        }
        try store.save(saved)
        let model = ProgressionModel(store: store)
        XCTAssertTrue(model.beginReviewSession(seed: 21, expectedEpoch: model.epoch))
        let before = model.state
        let epoch = model.epoch
        XCTAssertTrue(model.beginCourseReview(.all, expectedEpoch: epoch, seed: 42))
        let initial = try XCTUnwrap(model.state.courseReview)
        XCTAssertEqual(initial.skills, [.pairBeatsHighCard, .pairComparison])
        XCTAssertFalse(model.beginCourseReview(.unitB, expectedEpoch: epoch, seed: 19))
        XCTAssertFalse(model.closeFinishedCourseReview(from: initial, expectedEpoch: epoch))

        let source = try Data(contentsOf: store.url)
        try FileManager.default.removeItem(at: store.url)
        try FileManager.default.createDirectory(at: store.url, withIntermediateDirectories: false)
        XCTAssertFalse(model.applyCourseReview(.select(0), from: initial, expectedEpoch: epoch))
        XCTAssertNotNil(model.saveError)
        XCTAssertEqual(model.state.courseReview, initial)
        try FileManager.default.removeItem(at: store.url)
        try source.write(to: store.url)
        model.retrySave()

        let draft = try XCTUnwrap(model.state.courseReview)
        XCTAssertEqual(draft.selection, 0)
        XCTAssertEqual(draft.coveredCount, 0)
        XCTAssertFalse(model.applyCourseReview(.submit, from: initial, expectedEpoch: epoch))
        XCTAssertTrue(model.applyCourseReview(.submit, from: draft, expectedEpoch: epoch))
        XCTAssertEqual(model.state.courseReview?.coveredCount, 1)
        XCTAssertEqual(ProgressionModel(store: store).state, model.state)
        // The graded answer is kept in schema 20 history; nothing else changes.
        XCTAssertEqual(model.state.reviewHistory?.count, 1)
        XCTAssertEqual(model.state.reviewHistory?.first?.firstTry, true)
        var equivalent = model.state
        equivalent.courseReview = nil
        equivalent.reviewHistory = nil
        equivalent.revision = before.revision
        XCTAssertEqual(equivalent, before)

        try model.resetProgress()
        XCTAssertFalse(model.applyCourseReview(.submit, from: draft, expectedEpoch: epoch))
        XCTAssertNil(model.state.courseReview)
    }

    func testCheckedReviewCardCorrectionSavesWithDraftWithoutChangingFirstGrade() throws {
        var unit = UnitAProgress()
        while unit.lesson == .privateCards {
            let action: UnitAAction
            if let activity = unit.activity, activity.kind != .example, !unit.revealed {
                action = unit.selection == nil ? .select(activity.pickChoice(correct: true) ?? 1) : .submit
            } else {
                action = .advance
            }
            guard unit.apply(action) else { return XCTFail("Could not complete the private-card lesson") }
        }
        XCTAssertEqual(unit.lesson, .rankAndSuit)

        let initial = try XCTUnwrap(CourseReviewSession(scope: .unitA, eligibleSkills: [.privateCards], seed: 41))
        let activity = try XCTUnwrap(initial.activity)
        let pick = try XCTUnwrap(activity.pick)
        var review = initial
        XCTAssertTrue(review.apply(.select(try XCTUnwrap(activity.pickChoice(correct: false)))))
        XCTAssertTrue(review.apply(.submit))
        var correction = CardOwnershipAttempt(pick: pick)
        for card in pick.answer { XCTAssertTrue(correction.toggle(card)) }

        var state = ProgressState(unitA: unit, courseReview: review)
        state.courseReviewCardDraft = CardOwnershipDraft(activityID: activity.id, correction: correction)
        state.recordReviewAnswer(from: initial, to: review, day: DayKey(Date()))
        try store.save(state)
        let model = ProgressionModel(store: store)
        let pending = model.state
        let source = try Data(contentsOf: store.url)
        try FileManager.default.removeItem(at: store.url)
        try FileManager.default.createDirectory(at: store.url, withIntermediateDirectories: false)
        XCTAssertFalse(model.checkCourseReviewCorrection(from: review, expectedEpoch: model.epoch))
        XCTAssertNotNil(model.saveError)
        XCTAssertEqual(model.state, pending)
        try FileManager.default.removeItem(at: store.url)
        try source.write(to: store.url)
        model.retrySave()

        XCTAssertEqual(model.state.courseReview, review)
        XCTAssertEqual(model.state.courseReviewCardDraft?.correctionPhase, .correct)
        let history = try XCTUnwrap(model.state.reviewHistory)
        XCTAssertEqual(history.map(\.firstTry), [true, false])
        XCTAssertEqual(history.map(\.correct), [false, true])
        XCTAssertEqual(history.map(\.reviewSkill), [.privateCards, .privateCards])
        XCTAssertFalse(model.checkCourseReviewCorrection(from: review, expectedEpoch: model.epoch))
        XCTAssertEqual(ProgressionModel(store: store).state, model.state)
    }

    private func prepareFinishedOpening(_ model: ProgressionModel) {
        XCTAssertTrue(model.beginFirstLesson(seed: 17, expectedEpoch: model.epoch))
        XCTAssertTrue(model.saveFirstLesson(FirstLessonSnapshot(variationSeed: 17,
            step: .wrapUp, responses: Dictionary(uniqueKeysWithValues:
                (0..<5).map { ($0, FirstLessonSnapshot.Response.demonstrated) })),
            expectedEpoch: model.epoch))
    }

    func testOpeningSaveCannotReplaceItsComparisonVersion() throws {
        let model = ProgressionModel(store: store)
        XCTAssertTrue(model.beginFirstLesson(seed: 4, expectedEpoch: model.epoch))
        let original = model.state
        let bytes = try store.exportData()
        let legacy = FirstLessonSnapshot(variationSeed: 4, step: .teachPair, comparisonVersion: 1)
        XCTAssertFalse(model.saveFirstLesson(legacy, expectedEpoch: model.epoch))
        XCTAssertEqual(model.state, original)
        XCTAssertEqual(try store.exportData(), bytes)
    }

    func testLegacyOpeningContinuesWithoutReplacingCardsResponsesOrPlacement() throws {
        for step in [FirstLessonSnapshot.Step.welcome, .checkpoint, .preference] {
            var state = ProgressState()
            let responses: [Int: FirstLessonSnapshot.Response] = step == .welcome ? [:] : [0: .choice(1), 1: .demonstrated]
            let snapshot = FirstLessonSnapshot(variationSeed: 7, step: step,
                                               responses: responses, comparisonVersion: 1)
            state.pendingFirstLesson = snapshot
            try store.save(state)
            let model = ProgressionModel(store: store)
            var continued = snapshot
            continued.step = step == .welcome ? .teachPair : .comparison0
            XCTAssertTrue(model.saveFirstLesson(continued, expectedEpoch: model.epoch))
            let reloaded = ProgressionModel(store: store)
            XCTAssertEqual(reloaded.state.pendingFirstLesson, continued)
            XCTAssertNil(reloaded.state.placement)
            XCTAssertEqual(reloaded.state.answers, state.answers)
            var switched = continued
            switched.comparisonVersion = 2
            XCTAssertFalse(reloaded.saveFirstLesson(switched, expectedEpoch: reloaded.epoch))
        }
    }

    func testOpeningStopAndReloadPreserveSeedResponsesWithoutCompletionOrGrades() throws {
        let model = ProgressionModel(store: store)
        let epoch = model.epoch
        let before = model.state
        XCTAssertTrue(model.beginFirstLesson(seed: UInt64.max, expectedEpoch: epoch))
        let snapshot = FirstLessonSnapshot(variationSeed: UInt64.max, step: .checkpoint,
            responses: [0: .choice(1), 1: .demonstrated])
        XCTAssertTrue(model.saveFirstLesson(snapshot, expectedEpoch: epoch))
        XCTAssertFalse(model.completeFirstLesson(expectedEpoch: epoch))
        XCTAssertTrue(model.dismissFirstLesson(expectedEpoch: epoch))
        let reloaded = ProgressionModel(store: store)
        XCTAssertEqual(reloaded.state.pendingFirstLesson, snapshot)
        XCTAssertFalse(reloaded.shouldPresentFirstLesson)
        XCTAssertNil(reloaded.state.firstLessonCompleted)
        XCTAssertEqual(reloaded.state.answers, before.answers)
        XCTAssertEqual(reloaded.state.concepts, before.concepts)
        XCTAssertEqual(reloaded.state.nodes, before.nodes)
        XCTAssertEqual(reloaded.state.streak, before.streak)
    }

    func testOpeningRevealResumeAndFullFinish() throws {
        let model = ProgressionModel(store: store)
        XCTAssertTrue(model.beginFirstLesson(seed: 19, expectedEpoch: model.epoch))
        let reveal = FirstLessonSnapshot(variationSeed: 19, step: .exampleAnswer,
            responses: [0: .choice(2)])
        XCTAssertTrue(model.saveFirstLesson(reveal, expectedEpoch: model.epoch))
        let resumed = ProgressionModel(store: store)
        XCTAssertEqual(resumed.state.pendingFirstLesson, reveal)
        var finished = reveal
        finished.step = .wrapUp
        for index in 1..<5 { finished.responses[index] = .demonstrated }
        XCTAssertTrue(resumed.saveFirstLesson(finished, expectedEpoch: resumed.epoch))
        XCTAssertTrue(resumed.completeFirstLesson(expectedEpoch: resumed.epoch))
        let reloaded = ProgressionModel(store: store)
        XCTAssertNil(reloaded.state.pendingFirstLesson)
        XCTAssertEqual(reloaded.state.firstLessonCompleted, true)
        XCTAssertEqual(reloaded.state.openingDismissed, true)
        XCTAssertTrue(reloaded.state.answers.isEmpty)
    }

    func testOpeningAllowsRevisitedChoiceButRejectsChangedSeedDroppedResponsesAndStaleEpoch() throws {
        let model = ProgressionModel(store: store)
        let oldEpoch = model.epoch
        XCTAssertTrue(model.beginFirstLesson(seed: 3, expectedEpoch: oldEpoch))
        let reveal = FirstLessonSnapshot(variationSeed: 3, step: .exampleAnswer,
            responses: [0: .choice(1)])
        XCTAssertTrue(model.saveFirstLesson(reveal, expectedEpoch: oldEpoch))
        var changed = reveal
        changed.variationSeed = 4
        XCTAssertFalse(model.saveFirstLesson(changed, expectedEpoch: oldEpoch))
        changed = reveal
        changed.responses[0] = .choice(0)
        XCTAssertTrue(model.saveFirstLesson(changed, expectedEpoch: oldEpoch))
        XCTAssertEqual(ProgressionModel(store: store).state.pendingFirstLesson, changed)
        let revised = changed
        changed.responses = [:]
        changed.step = .example
        XCTAssertFalse(model.saveFirstLesson(changed, expectedEpoch: oldEpoch))
        let backup = try model.exportData()
        try model.resetProgress()
        XCTAssertNil(model.state.pendingFirstLesson)
        XCTAssertNil(model.state.openingDismissed)
        XCTAssertFalse(model.dismissFirstLesson(expectedEpoch: oldEpoch))
        try model.importData(backup)
        XCTAssertEqual(model.state.pendingFirstLesson, revised)
        XCTAssertFalse(model.saveFirstLesson(reveal, expectedEpoch: oldEpoch))
    }

    func testOpeningFailedRevealSaveAndDismissalKeepDiskUnchangedUntilRetry() throws {
        let model = ProgressionModel(store: store)
        XCTAssertTrue(model.beginFirstLesson(seed: 7, expectedEpoch: model.epoch))
        let before = model.state
        let bytes = try store.exportData()
        let reveal = FirstLessonSnapshot(variationSeed: 7, step: .exampleAnswer,
            responses: [0: .demonstrated])
        try withReadOnlyDirectory {
            XCTAssertFalse(model.saveFirstLesson(reveal, expectedEpoch: model.epoch))
            XCTAssertEqual(model.state, before)
            XCTAssertEqual(try store.exportData(), bytes)
            XCTAssertFalse(model.dismissFirstLesson(expectedEpoch: model.epoch))
            XCTAssertNotNil(model.saveError)
        }
        model.retrySave()
        XCTAssertEqual(ProgressionModel(store: store).state.pendingFirstLesson, reveal)
        XCTAssertTrue(model.dismissFirstLesson(expectedEpoch: model.epoch))
    }

    func testOpeningDismissalFailureRetriesWithoutClaimingCompletion() throws {
        let model = ProgressionModel(store: store)
        XCTAssertTrue(model.beginFirstLesson(seed: 2, expectedEpoch: model.epoch))
        let snapshot = FirstLessonSnapshot(variationSeed: 2, step: .checkpoint,
            responses: [0: .demonstrated, 1: .choice(0)])
        XCTAssertTrue(model.saveFirstLesson(snapshot, expectedEpoch: model.epoch))
        let bytes = try store.exportData()
        try withReadOnlyDirectory {
            XCTAssertFalse(model.dismissFirstLesson(expectedEpoch: model.epoch))
            XCTAssertNil(model.state.openingDismissed)
            XCTAssertEqual(model.state.pendingFirstLesson, snapshot)
            XCTAssertEqual(try store.exportData(), bytes)
        }
        model.retrySave()
        let reloaded = ProgressionModel(store: store)
        XCTAssertEqual(reloaded.state.openingDismissed, true)
        XCTAssertEqual(reloaded.state.pendingFirstLesson, snapshot)
        XCTAssertNil(reloaded.state.firstLessonCompleted)
    }

    func testInvalidOpeningStorePreservesRecoveryBytesAndImportDoesNotReplaceHistory() throws {
        var invalid = ProgressState()
        invalid.pendingFirstLesson = FirstLessonSnapshot(variationSeed: 0,
            step: .exampleAnswer, responses: [:])
        let bytes = try JSONEncoder().encode(invalid)
        try bytes.write(to: store.url)
        let damaged = ProgressionModel(store: store)
        XCTAssertNotNil(damaged.unreadable)
        XCTAssertFalse(damaged.shouldPresentFirstLesson)
        XCTAssertFalse(damaged.beginFirstLesson(seed: 1, expectedEpoch: damaged.epoch))
        XCTAssertEqual(try Data(contentsOf: store.url), bytes)

        try FileManager.default.removeItem(at: store.url)
        let model = ProgressionModel(store: store)
        prepareFinishedOpening(model)
        let original = model.state
        XCTAssertThrowsError(try model.importData(bytes))
        XCTAssertEqual(model.state, original)
    }

    func testOpeningRejectsActionTrapWithoutReplacingSavedSnapshotOrHistory() throws {
        let model = ProgressionModel(store: store)
        XCTAssertTrue(model.beginFirstLesson(seed: 12, expectedEpoch: model.epoch))
        let checkpoint = FirstLessonSnapshot(variationSeed: 12, step: .checkpoint,
            responses: [0: .choice(1), 1: .demonstrated])
        XCTAssertTrue(model.saveFirstLesson(checkpoint, expectedEpoch: model.epoch))
        let original = model.state
        let bytes = try store.exportData()
        for step in [FirstLessonSnapshot.Step.actions, .pot, .blinds, .flow, .bestFive] {
            var trap = checkpoint
            trap.step = step
            XCTAssertFalse(model.saveFirstLesson(trap, expectedEpoch: model.epoch))
            var imported = original
            imported.pendingFirstLesson = trap
            XCTAssertThrowsError(try model.importData(JSONEncoder().encode(imported)))
            XCTAssertEqual(model.state, original)
            XCTAssertEqual(try store.exportData(), bytes)
        }
    }

    func testHistoricalOpeningMarkerSuppressesGuideWithoutFabricatingSnapshot() throws {
        var old = ProgressState(firstLessonCompleted: true)
        old.concepts["retired"] = ConceptRecord()
        try store.save(old)
        let model = ProgressionModel(store: store)
        XCTAssertFalse(model.shouldPresentFirstLesson)
        XCTAssertNil(model.state.pendingFirstLesson)
        XCTAssertNil(model.state.openingDismissed)
        XCTAssertEqual(model.state.concepts, old.concepts)
    }

    func testFreshProgressPresentsFirstLesson() {
        let model = ProgressionModel(store: store)

        XCTAssertTrue(model.shouldPresentFirstLesson)
    }

    func testRoundCommitAndNextAreDurableAndIdempotent() throws {
        let model = ProgressionModel(store: store)
        let epoch = model.epoch
        XCTAssertTrue(model.beginRound(concept: .showdown, seed: 77,
                                       roundID: "round-1", expectedEpoch: epoch))
        XCTAssertTrue(model.advanceRoundIntroduction(roundID: "round-1", skip: true,
            expectedEpoch: epoch))
        let winner = gradeShowdown(answer: 0,
            spot: ShowdownSpotGenerator.spot(baseSeed: 77, index: 2)).winner
        let input = try JSONEncoder().encode(SavedDrillInput.integer(winner))
        let reveal = try JSONEncoder().encode(SavedDrillReveal(band: "spotOn"))
        XCTAssertTrue(model.commitRoundAnswer(roundID: "round-1", attemptID: "attempt-1",
            ordinal: 0, band: .spotOn, language: "ko", assisted: false,
            input: input, reveal: reveal, eligibleSeconds: 3, expectedEpoch: epoch))
        XCTAssertTrue(model.commitRoundAnswer(roundID: "round-1", attemptID: "attempt-1",
            ordinal: 0, band: .spotOn, language: "ko", assisted: false,
            input: input, reveal: reveal, eligibleSeconds: 3, expectedEpoch: epoch))
        XCTAssertEqual(model.record(for: .showdown).total, 1)
        XCTAssertEqual(model.state.dailySummaries.first?.exact, 1)
        XCTAssertEqual(model.state.dailySummaries.first?.eligibleCorrectSeconds, 3)
        XCTAssertEqual(ProgressionModel(store: store).state.activeRound?.phase, .reveal)
        XCTAssertEqual(ProgressionModel(store: store).state.activeRound?.answers.first?.input, input)
        XCTAssertTrue(model.nextRoundQuestion(roundID: "round-1", afterOrdinal: 0,
                                               expectedEpoch: epoch))
        XCTAssertTrue(model.nextRoundQuestion(roundID: "round-1", afterOrdinal: 0,
                                               expectedEpoch: epoch))
        XCTAssertEqual(model.state.activeRound?.ordinal, 1)
        XCTAssertEqual(ProgressionModel(store: store).state.activeRound?.ordinal, 1)
    }

    func testRoundIntroAndDraftResumeWithoutGrading() throws {
        let model = ProgressionModel(store: store)
        let epoch = model.epoch
        XCTAssertTrue(model.beginRound(concept: .outs, seed: 18, roundID: "intro-round",
                                       expectedEpoch: epoch))
        XCTAssertEqual(ProgressionModel(store: store).state.activeRound?.introPhase, .show)
        XCTAssertTrue(model.setRoundShowBeat(roundID: "intro-round", index: 1,
            expectedEpoch: epoch))
        XCTAssertEqual(ProgressionModel(store: store).state.activeRound?.showBeatIndex, 1)
        XCTAssertTrue(model.advanceRoundIntroduction(roundID: "intro-round", skip: false,
            expectedEpoch: epoch))
        XCTAssertEqual(ProgressionModel(store: store).state.activeRound?.introPhase, .together)
        XCTAssertTrue(model.saveRoundGuidedDraft(roundID: "intro-round",
            input: .integerText("0"), expectedEpoch: epoch))
        XCTAssertEqual(ProgressionModel(store: store).state.activeRound?.guidedDraft?.input,
                       .integerText("0"))
        let guidedBand = gradeOuts(estimate: 0,
            spot: OutsSpotGenerator.spot(baseSeed: 18, index: 1)).band
        let guidedInput = try JSONEncoder().encode(SavedDrillInput.integer(0))
        let guidedReveal = try JSONEncoder().encode(SavedDrillReveal(
            band: guidedBand.rawValue))
        XCTAssertTrue(model.commitRoundGuidedAnswer(roundID: "intro-round",
            band: guidedBand,
            input: guidedInput,
            reveal: guidedReveal,
            expectedEpoch: epoch))
        XCTAssertEqual(ProgressionModel(store: store).state.activeRound?.guidedAnswer?.band,
                       guidedBand.rawValue)
        XCTAssertEqual(model.record(for: .outs).total, 0)
        XCTAssertTrue(model.advanceRoundIntroduction(roundID: "intro-round", skip: true,
            expectedEpoch: epoch))
        XCTAssertNil(model.state.activeRound?.guidedAnswer)
        XCTAssertTrue(model.saveRoundDraft(roundID: "intro-round", ordinal: 0,
            input: .integerText("12"), expectedEpoch: epoch))
        let relaunched = ProgressionModel(store: store)
        XCTAssertEqual(relaunched.state.activeRound?.draft?.input, .integerText("12"))
        XCTAssertTrue(relaunched.state.introducedConcepts.contains(Concept.outs.rawValue))
        XCTAssertEqual(relaunched.record(for: .outs).total, 0)
        XCTAssertFalse(model.saveRoundDraft(roundID: "intro-round", ordinal: 1,
            input: .integerText("13"), expectedEpoch: epoch))
    }

    func testReviewCommitResumeAndNextAreAtomicAndIdempotent() throws {
        let yesterday = Date().addingTimeInterval(-86_400)
        var initial = ProgressState()
        initial.concepts[Concept.showdown.rawValue] = ConceptRecord(
            review: ReviewState(stability: 1, difficulty: 5,
                lastReview: yesterday.addingTimeInterval(-86_400),
                due: yesterday, reps: 1), correct: 1, total: 1)
        try store.save(initial)
        let model = ProgressionModel(store: store)
        let epoch = model.epoch
        XCTAssertTrue(model.beginReviewSession(seed: 17, expectedEpoch: epoch))
        let id = try XCTUnwrap(model.state.activeReviewSession?.id)
        let winner = gradeShowdown(answer: 0,
            spot: ShowdownSpotGenerator.spot(baseSeed: 17, index: 2)).winner
        let input = try JSONEncoder().encode(SavedDrillInput.integer(winner))
        let reveal = try JSONEncoder().encode(SavedDrillReveal(band: "spotOn"))
        XCTAssertTrue(model.commitReviewAnswer(sessionID: id, attemptID: "review-a",
            ordinal: 0, band: .spotOn, input: input, reveal: reveal,
            language: .english, expectedEpoch: epoch))
        XCTAssertTrue(model.commitReviewAnswer(sessionID: id, attemptID: "review-a",
            ordinal: 0, band: .spotOn, input: input, reveal: reveal,
            language: .english, expectedEpoch: epoch))
        XCTAssertEqual(model.record(for: .showdown).total, 2)
        XCTAssertEqual(ProgressionModel(store: store).state.activeReviewSession?.phase, .reveal)
        XCTAssertTrue(model.nextReviewQuestion(sessionID: id, afterOrdinal: 0,
            expectedEpoch: epoch))
        XCTAssertEqual(model.state.activeReviewSession?.phase, .finished)
        XCTAssertTrue(model.dismissFinishedReviewSession(sessionID: id,
            expectedEpoch: epoch))
        XCTAssertNil(ProgressionModel(store: store).state.activeReviewSession)
    }

    func testFailedRoundWriteBlocksLaterAnswersUntilRetry() throws {
        let model = ProgressionModel(store: store)
        let epoch = model.epoch
        XCTAssertTrue(model.beginRound(concept: .outs, seed: 1, expectedEpoch: epoch))
        let id = try XCTUnwrap(model.state.activeRound?.id)
        XCTAssertTrue(model.advanceRoundIntroduction(roundID: id, skip: true,
            expectedEpoch: epoch))
        let input = try JSONEncoder().encode(SavedDrillInput.integer(999))
        let reveal = try JSONEncoder().encode(SavedDrillReveal(band: "off"))
        let prior = try store.exportData()
        try withReadOnlyDirectory {
            XCTAssertFalse(model.commitRoundAnswer(roundID: id, attemptID: "a1",
                ordinal: 0, band: .off, language: "en", assisted: false,
                input: input, reveal: reveal, expectedEpoch: epoch))
            XCTAssertNotNil(model.saveError)
            XCTAssertEqual(try store.exportData(), prior)
            XCTAssertEqual(model.record(for: .outs).total, 0)
            XCTAssertFalse(model.commitRoundAnswer(roundID: id, attemptID: "a2",
                ordinal: 0, band: .off, language: "en", assisted: false,
                input: input, reveal: reveal, expectedEpoch: epoch))
            XCTAssertEqual(try store.importData(model.exportData()).activeRound?.answers.count, 1)
        }
        model.retrySave()
        XCTAssertNil(model.saveError)
        XCTAssertEqual(ProgressionModel(store: store).record(for: .outs).total, 1)
        XCTAssertTrue(model.commitRoundAnswer(roundID: id, attemptID: "a1",
            ordinal: 0, band: .off, language: "en", assisted: false,
            input: input, reveal: reveal, expectedEpoch: epoch))
        XCTAssertEqual(model.record(for: .outs).total, 1)
    }

    func testResetInvalidatesOldRoundAndPlacementNeverAwardsProgress() throws {
        let model = ProgressionModel(store: store)
        let oldEpoch = model.epoch
        XCTAssertTrue(model.setPlacement(report: .playRegularly,
            answers: ["showdown": "pair", "pot": "include-blinds",
                      "price": "compare-call-to-pot"], skipped: false,
            expectedEpoch: oldEpoch))
        XCTAssertEqual(model.state.placement?.recommendedConcept, Concept.rangeRead.rawValue)
        XCTAssertTrue(model.state.nodes.isEmpty)
        XCTAssertTrue(model.state.concepts.isEmpty)
        try model.resetProgress()
        XCTAssertNotEqual(model.epoch, oldEpoch)
        XCTAssertFalse(model.beginRound(concept: .showdown, seed: 1,
                                        expectedEpoch: oldEpoch))
        XCTAssertNil(model.state.placement)
    }

    func testDemoStateRoundTripsThroughTheProductionStore() throws {
        let demo = ProgressionModel.demoState()

        try store.save(demo)

        guard case let .loaded(reloaded) = store.load() else {
            return XCTFail("The seeded demo state must be valid persisted progress")
        }
        XCTAssertEqual(reloaded, demo)
    }

    func testCompletingFirstLessonStartsUnitAWithoutAwardingLessonCredit() throws {
        let model = ProgressionModel(store: store)
        prepareFinishedOpening(model)
        let before = model.state

        model.completeFirstLesson(expectedEpoch: model.epoch)

        XCTAssertFalse(model.shouldPresentFirstLesson)
        XCTAssertEqual(model.state.firstLessonCompleted, true)
        XCTAssertEqual(model.state.concepts, before.concepts)
        XCTAssertEqual(model.state.nodes, before.nodes)
        XCTAssertEqual(model.state.answers, before.answers)
        XCTAssertEqual(model.state.streak, before.streak)
        let restored = ProgressionModel(store: store)
        XCTAssertEqual(restored.state.firstLessonCompleted, true)
        XCTAssertEqual(restored.state.unitA, UnitAProgress())
        XCTAssertEqual(restored.state.unitA?.completedLessons, 0)
    }

    func testCompletingOpeningDoesNotReplaceAnExistingLegacySession() throws {
        let model = ProgressionModel(store: store)
        prepareFinishedOpening(model)
        let node = try XCTUnwrap(Curriculum.node(id: "u1-showdown"))
        XCTAssertTrue(model.beginNodeSession(node, seed: 31, expectedEpoch: model.epoch))
        let originalSession = try XCTUnwrap(model.state.activeNodeSession)

        XCTAssertFalse(model.openingContinuesToUnitA)
        XCTAssertTrue(model.completeFirstLesson(expectedEpoch: model.epoch))
        XCTAssertNil(model.state.unitA)
        XCTAssertEqual(ProgressionModel(store: store).state.activeNodeSession, originalSession)
    }

    func testUnitASaveFailureAndStaleEventsPreserveTheDurableActivity() throws {
        let model = ProgressionModel(store: store)
        let epoch = model.epoch
        XCTAssertTrue(model.beginUnitA(expectedEpoch: epoch))
        let initial = try XCTUnwrap(model.state.unitA)
        let previousBytes = try Data(contentsOf: store.url)
        try FileManager.default.removeItem(at: store.url)
        try FileManager.default.createDirectory(at: store.url, withIntermediateDirectories: false)

        XCTAssertFalse(model.applyUnitA(.advance, from: initial, expectedEpoch: epoch))
        XCTAssertNotNil(model.saveError)
        XCTAssertEqual(model.state.unitA, initial)

        try FileManager.default.removeItem(at: store.url)
        try previousBytes.write(to: store.url)
        model.retrySave()
        XCTAssertNil(model.saveError)
        let updated = try XCTUnwrap(model.state.unitA)
        XCTAssertNotEqual(initial.activity?.id, updated.activity?.id)
        XCTAssertEqual(ProgressionModel(store: store).state.unitA, updated)
        XCTAssertFalse(model.applyUnitA(.advance, from: initial, expectedEpoch: epoch))

        try model.resetProgress()
        XCTAssertTrue(model.beginUnitA(expectedEpoch: model.epoch))
        XCTAssertFalse(model.applyUnitA(.advance, from: initial, expectedEpoch: epoch))
        XCTAssertEqual(model.state.unitA, initial)
    }

    func testBasicsLessonIsSuggestedUntilFinishedAndWritesOnlyItsMarker() throws {
        let model = ProgressionModel(store: store)
        let before = model.state
        XCTAssertTrue(model.shouldSuggestBasicsLesson)

        model.completeBasicsLesson()

        XCTAssertFalse(model.shouldSuggestBasicsLesson)
        XCTAssertEqual(model.state.basicsLessonCompleted, true)
        XCTAssertEqual(model.state.concepts, before.concepts)
        XCTAssertEqual(model.state.nodes, before.nodes)
        XCTAssertEqual(model.state.answers, before.answers)
        XCTAssertEqual(model.state.streak, before.streak)
        XCTAssertEqual(ProgressionModel(store: store).state.basicsLessonCompleted, true)
    }

    func testLearnerWithAClearedLessonIsNotSentBackToBasics() throws {
        var started = ProgressState()
        started.nodes["u1-showdown"] = NodeRecord(cleared: true, attempts: 1)
        try store.save(started)

        XCTAssertFalse(ProgressionModel(store: store).shouldSuggestBasicsLesson)
    }

    func testFailedFirstLessonCompletionKeepsSavedProgressAndCanRetry() throws {
        let model = ProgressionModel(store: store)
        prepareFinishedOpening(model)
        let savedBefore = try store.exportData()

        try withReadOnlyDirectory {
            model.completeFirstLesson(expectedEpoch: model.epoch)

            XCTAssertNil(model.state.firstLessonCompleted)
            XCTAssertNotNil(model.saveError)
            XCTAssertEqual(try store.exportData(), savedBefore)
            XCTAssertEqual(try store.importData(model.exportData()).firstLessonCompleted, true)
        }

        model.retrySave()

        XCTAssertNil(model.saveError)
        XCTAssertEqual(ProgressionModel(store: store).state.firstLessonCompleted, true)
    }

    func testHistoricalProgressSkipsFirstLessonWithoutRewritingIt() throws {
        var historical = ProgressState()
        historical.concepts["retired-concept"] = ConceptRecord()
        try store.save(historical)

        let model = ProgressionModel(store: store)

        XCTAssertFalse(model.shouldPresentFirstLesson)
        XCTAssertNil(model.state.firstLessonCompleted)
    }

    func testLegacyMigratedTotalsSkipFirstLesson() throws {
        let legacy = try JSONSerialization.data(withJSONObject: [
            "streak": 2, "correct": 4, "total": 6,
        ])
        try legacy.write(to: dir.appendingPathComponent("outs-progress.json"))

        let model = ProgressionModel(store: store)

        XCTAssertEqual(model.record(for: .outs).total, 6)
        XCTAssertFalse(model.shouldPresentFirstLesson)
        XCTAssertNil(model.state.firstLessonCompleted)
    }

    func testImportedHistoricalProgressSkipsFirstLesson() throws {
        let model = ProgressionModel(store: store)
        var imported = ProgressState()
        imported.answers.append(AnswerRecord(concept: .showdown, at: Date(), correct: true))

        try model.importData(JSONEncoder().encode(imported))

        XCTAssertFalse(model.shouldPresentFirstLesson)
        XCTAssertNil(model.state.firstLessonCompleted)
    }

    func testUnreadableStoreStillRequiresRecoveryBeforeFirstLesson() throws {
        try Data("{ damaged".utf8).write(to: store.url)
        let model = ProgressionModel(store: store)

        XCTAssertNotNil(model.unreadable)
        XCTAssertFalse(model.shouldPresentFirstLesson)
    }

    func testFailedImportLeavesDisplayedProgressUnchanged() throws {
        var original = ProgressState()
        original.streak.current = 7
        try store.save(original)
        let model = ProgressionModel(store: store)
        // An unavailable destination reproduces a write failure after valid decoding.
        let moved = dir.appendingPathExtension("unavailable")
        try FileManager.default.moveItem(at: dir, to: moved)
        defer { try? FileManager.default.removeItem(at: moved) }
        try Data("blocked directory".utf8).write(to: dir)
        var replacement = ProgressState()
        replacement.streak.current = 99

        XCTAssertThrowsError(try model.importData(JSONEncoder().encode(replacement)))
        XCTAssertEqual(model.state, original)
        XCTAssertEqual(try JSONDecoder().decode(ProgressState.self,
            from: Data(contentsOf: moved.appendingPathComponent("progression.json"))), original)
    }

    func testFutureStoreRequiresRecoveryAndRetainsItsBytes() throws {
        var future = ProgressState()
        future.schemaVersion = ProgressState.currentSchemaVersion + 1
        let bytes = try JSONEncoder().encode(future)
        try bytes.write(to: store.url)

        let model = ProgressionModel(store: store)

        XCTAssertNotNil(model.unreadable)
        XCTAssertEqual(try Data(contentsOf: store.url), bytes)
    }

    func testFailedInitialSaveIsVisibleAndCanBeRetried() throws {
        try FileManager.default.removeItem(at: dir)
        try Data("blocked directory".utf8).write(to: dir)
        let model = ProgressionModel(store: store)
        XCTAssertNotNil(model.saveError)

        try FileManager.default.removeItem(at: dir)
        model.retrySave()

        XCTAssertNil(model.saveError)
        XCTAssertEqual(ProgressionModel(store: store).state, model.state)
    }

    func testFailedAnswerSaveCanBeExportedAndRetriedWithoutLosingAnswers() throws {
        let model = ProgressionModel(store: store)
        let previousBytes = try store.exportData()
        try withReadOnlyDirectory {
            model.record(concept: .outs, band: .spotOn)
            model.record(concept: .potOdds, band: .close)

            XCTAssertNotNil(model.saveError)
            XCTAssertEqual(try store.exportData(), previousBytes)
            let exported = try store.importData(model.exportData())
            XCTAssertEqual(exported.record(for: .outs).total, 1)
            XCTAssertEqual(exported.record(for: .potOdds).total, 0)
        }

        model.retrySave()

        XCTAssertNil(model.saveError)
        XCTAssertEqual(ProgressionModel(store: store).state, model.state)
        XCTAssertEqual(model.record(for: .outs).total, 1)
        XCTAssertEqual(model.record(for: .potOdds).total, 0)
    }

    func testFailedResetKeepsDisplayedAndSavedProgress() throws {
        let model = ProgressionModel(store: store)
        model.record(concept: .outs, band: .spotOn)
        let original = model.state
        let bytes = try store.exportData()

        try withReadOnlyDirectory {
            XCTAssertThrowsError(try model.resetProgress())
            XCTAssertEqual(model.state, original)
            XCTAssertEqual(try store.exportData(), bytes)
        }
    }

    func testFailedRecoveryKeepsRecoveryScreenAndOriginalBytes() throws {
        let bytes = Data("{ damaged".utf8)
        try bytes.write(to: store.url)
        let model = ProgressionModel(store: store)

        try withReadOnlyDirectory {
            XCTAssertThrowsError(try model.resetProgress())
            XCTAssertThrowsError(try model.importData(JSONEncoder().encode(ProgressState())))
            XCTAssertNotNil(model.unreadable)
            XCTAssertEqual(try store.exportData(), bytes)
        }
    }

    func testSuccessfulRecoveryPreservesOriginalAndSurvivesRelaunch() throws {
        let bytes = Data("{ damaged".utf8)
        try bytes.write(to: store.url)
        let model = ProgressionModel(store: store)

        try model.resetProgress()

        XCTAssertNil(model.unreadable)
        XCTAssertNil(model.saveError)
        XCTAssertEqual(model.state, ProgressState())
        XCTAssertEqual(ProgressionModel(store: store).state, model.state)
        let recovery = try XCTUnwrap(FileManager.default.contentsOfDirectory(
            at: dir, includingPropertiesForKeys: nil).first {
                $0.lastPathComponent != store.url.lastPathComponent
            })
        XCTAssertEqual(try Data(contentsOf: recovery), bytes)
    }

    func testSuccessfulImportUpdatesBothMemoryAndDisk() throws {
        let model = ProgressionModel(store: store)
        var replacement = ProgressState()
        replacement.streak.current = 9

        try model.importData(JSONEncoder().encode(replacement))

        XCTAssertEqual(model.state, replacement)
        XCTAssertEqual(ProgressionModel(store: store).state, replacement)
        XCTAssertNil(model.unreadable)
        XCTAssertNil(model.saveError)
    }

    func testInvalidImportDoesNotChangeRecoveryStateOrBytes() throws {
        let bytes = Data("{ damaged".utf8)
        try bytes.write(to: store.url)
        let model = ProgressionModel(store: store)

        XCTAssertThrowsError(try model.importData(Data("not a backup".utf8)))

        XCTAssertNotNil(model.unreadable)
        XCTAssertEqual(try model.exportData(), bytes)
    }

    func testSemanticallyInvalidImportLeavesHealthyProgressAndBytesUnchanged() throws {
        var original = ProgressState()
        original.streak.current = 4
        original.streak.longest = 4
        try store.save(original)
        let originalBytes = try store.exportData()
        let model = ProgressionModel(store: store)
        var invalid = ProgressState()
        invalid.concepts[Concept.outs.rawValue] = ConceptRecord(
            review: ReviewState(stability: 1e100, difficulty: 5,
                                lastReview: Date(), due: Date(), reps: 1),
            correct: 1, total: 1)

        XCTAssertThrowsError(try model.importData(JSONEncoder().encode(invalid))) { error in
            XCTAssertEqual(error as? StoreError, .invalidProgress)
        }
        XCTAssertEqual(model.state, original)
        XCTAssertEqual(try store.exportData(), originalBytes)
        XCTAssertFalse(try FileManager.default.contentsOfDirectory(
            at: dir, includingPropertiesForKeys: nil).contains {
                $0.lastPathComponent.contains("recovery-")
            })
    }

    func testProgressFileReaderReadsSmallFileOffTheViewCallback() async throws {
        let url = dir.appendingPathComponent("backup.json")
        let bytes = try JSONEncoder().encode(ProgressState())
        try bytes.write(to: url)

        let target = ProgressionModel(store: store)
        let prepared = try await ProgressFileReader.readAndValidate(
            url, expectedEpoch: target.epoch, expectedRevision: target.state.revision)
        try target.importPrepared(prepared)
        XCTAssertEqual(target.state, ProgressState())
    }

    func testProgressFileReaderRejectsOversizedFile() async throws {
        let url = dir.appendingPathComponent("oversized.json")
        try Data(repeating: 0, count: ProgressionStore.maximumFileBytes + 1).write(to: url)

        do {
            _ = try await ProgressFileReader.readAndValidate(
                url, expectedEpoch: UUID(), expectedRevision: 0)
            XCTFail("oversized imports must be rejected before decoding")
        } catch {
            XCTAssertEqual(error as? StoreError,
                           .fileTooLarge(maximumBytes: ProgressionStore.maximumFileBytes))
        }
    }

    func testPreparedImportDoesNotChangeMemoryWhenReplacementWriteFails() async throws {
        var replacement = ProgressState()
        replacement.streak.current = 9
        replacement.streak.longest = 9
        let source = dir.appendingPathComponent("prepared-backup.json")
        try JSONEncoder().encode(replacement).write(to: source)
        let model = ProgressionModel(store: store)
        let prepared = try await ProgressFileReader.readAndValidate(
            source, expectedEpoch: model.epoch, expectedRevision: model.state.revision)
        let original = model.state

        try withReadOnlyDirectory {
            XCTAssertThrowsError(try model.importPrepared(prepared))
            XCTAssertEqual(model.state, original)
        }
    }

    func testPreparedImportCannotReplaceAnUnsavedAnswerWithSamePublishedRevision() throws {
        let model = ProgressionModel(store: store)
        var replacement = ProgressState()
        replacement.streak.current = 4
        replacement.streak.longest = 4
        let prepared = PreparedProgressImport(state: replacement,
            expectedEpoch: model.epoch, expectedRevision: model.state.revision)
        let originalBytes = try store.exportData()

        try withReadOnlyDirectory {
            XCTAssertFalse(model.record(concept: .outs, band: .spotOn))
            XCTAssertNotNil(model.saveError)
            XCTAssertThrowsError(try model.importPrepared(prepared)) { error in
                XCTAssertEqual(error as? ProgressCommandError, .unsavedProgress)
            }
            XCTAssertEqual(try store.exportData(), originalBytes)
            XCTAssertEqual(try store.importData(model.exportData()).record(for: .outs).total, 1)
        }
        model.retrySave()
        XCTAssertEqual(model.record(for: .outs).total, 1)
        XCTAssertThrowsError(try model.importPrepared(prepared)) { error in
            XCTAssertEqual(error as? ProgressCommandError, .staleImport)
        }
    }

    func testFilePickerCancellationIsNotPresentedAsFailure() {
        let cancellation = NSError(domain: NSCocoaErrorDomain, code: NSUserCancelledError)
        XCTAssertTrue(ProgressFileFailure.isCancellation(cancellation))
        XCTAssertTrue(ProgressFileFailure.isCancellation(CancellationError()))
    }

    func testUnreadableStoreExposesOriginalFileForRecoveryExport() throws {
        let bytes = Data("{ damaged".utf8)
        try bytes.write(to: store.url)

        let model = ProgressionModel(store: store)

        XCTAssertEqual(model.recoveryFileURL, store.url)
        XCTAssertEqual(try Data(contentsOf: try XCTUnwrap(model.recoveryFileURL)), bytes)
    }

    func testOrdinaryWritesCannotOverwriteAnUnreadableStore() throws {
        let bytes = Data("{ damaged".utf8)
        try bytes.write(to: store.url)
        let model = ProgressionModel(store: store)

        model.record(concept: .outs, band: .spotOn)
        let node = try XCTUnwrap(Curriculum.node(id: "u1-showdown"))
        let scheduled = Curriculum.sessionConcepts(for: node)
        model.completeNode(node, scheduled: scheduled,
                           evidence: [.showdown: SessionEvidence(attempted: 5, spotOn: 5)])
        model.retrySave()

        XCTAssertNotNil(model.unreadable)
        XCTAssertNil(model.saveError)
        XCTAssertEqual(model.state, ProgressState())
        XCTAssertEqual(try store.exportData(), bytes)
    }

    func testDueAnswerPersistsStreakCreditWithTheAnswer() throws {
        let now = Date(timeIntervalSince1970: 1_785_000_000)
        var original = ProgressState()
        for concept in [Concept.outs, .combos] {
            original.updateRecord(for: concept) {
                $0.total = 5
                $0.review = ReviewState(stability: 5, difficulty: 5,
                    lastReview: now.addingTimeInterval(-172800),
                    due: now.addingTimeInterval(-86400), reps: 2)
            }
        }
        try store.save(original)
        let model = ProgressionModel(store: store)

        model.record(concept: .outs, band: .spotOn, now: now)

        XCTAssertEqual(model.state.streak.current, 1)
        XCTAssertEqual(model.dueConcepts(now: now), [.combos])
        XCTAssertEqual(ProgressionModel(store: store).state, model.state)
    }

    func testBasicsChallengePracticesPositionBeforeAwardingMastery() throws {
        let now = Date(timeIntervalSince1970: 1_785_000_000)
        var original = ProgressState()
        original.updateRecord(for: .position) {
            $0.total = 5; $0.correct = 5; $0.tier = .proficient
            $0.proficientAt = now.addingTimeInterval(-86400)
        }
        // Position has three steps, so only the challenge's third step, dealt at the
        // learner's passed third step, can master it (D53).
        original.nodes["u1-position.3"] = NodeRecord(cleared: true, attempts: 1)
        try store.save(original)
        let model = ProgressionModel(store: store)
        // The basics challenge is the one that mixes position in (D48).
        let boss = try XCTUnwrap(Curriculum.node(id: "u1-boss.3"))
        let concepts = Curriculum.sessionConcepts(for: boss, seed: 7)
        XCTAssertEqual(concepts.count, 6)
        XCTAssertEqual(concepts.filter { $0 == .position }.count, 3)
        var evidence: [Concept: SessionEvidence] = [:]
        for concept in concepts {
            model.record(concept: concept, band: .spotOn, now: now)
            evidence[concept, default: SessionEvidence()].record(spotOn: true)
        }
        model.completeNode(boss, scheduled: concepts, evidence: evidence, now: now)

        XCTAssertEqual(model.record(for: .position).total, 8)
        XCTAssertEqual(model.record(for: .position).tier, .mastered)
    }

    func testCompletedAllWrongLessonIsNotPassedAndClaimsNoProficiency() throws {
        let model = ProgressionModel(store: store)
        let node = try XCTUnwrap(Curriculum.node(id: "u1-showdown"))
        let scheduled = Curriculum.sessionConcepts(for: node)
        for _ in scheduled { model.record(concept: .showdown, band: .off) }

        XCTAssertTrue(model.completeNode(node, scheduled: scheduled,
                                         evidence: [.showdown: SessionEvidence(
                                            attempted: scheduled.count, spotOn: 0)]))
        XCTAssertEqual(model.status(of: node), .available)
        XCTAssertEqual(model.state.nodes[node.id]?.best, LessonScore(right: 0, questions: 3))
        XCTAssertEqual(model.record(for: .showdown).tier, .attempted)
    }

    func testAChallengePassesWithFourOfSixRight() throws {
        let model = ProgressionModel(store: store)
        let boss = try XCTUnwrap(Curriculum.node(id: "u1-boss"))
        let scheduled = Curriculum.sessionConcepts(for: boss, seed: 2)
        XCTAssertEqual(scheduled.count, 6)
        func evidence(right: Int) -> [Concept: SessionEvidence] {
            var result: [Concept: SessionEvidence] = [:]
            for (index, concept) in scheduled.enumerated() {
                result[concept, default: SessionEvidence()].record(spotOn: index < right)
            }
            return result
        }
        XCTAssertTrue(model.completeNode(boss, scheduled: scheduled, evidence: evidence(right: 3)))
        XCTAssertNotEqual(model.status(of: boss), .cleared)
        XCTAssertTrue(model.completeNode(boss, scheduled: scheduled, evidence: evidence(right: 4)))
        XCTAssertEqual(model.status(of: boss), .cleared)
        XCTAssertEqual(model.state.nodes[boss.id]?.attempts, 2)
        XCTAssertEqual(model.state.nodes[boss.id]?.best, LessonScore(right: 4, questions: 6))
    }

    func testIncompleteEvidenceCannotClearNode() throws {
        let model = ProgressionModel(store: store)
        let node = try XCTUnwrap(Curriculum.node(id: "u1-showdown"))
        let scheduled = Curriculum.sessionConcepts(for: node)

        XCTAssertFalse(model.completeNode(node, scheduled: scheduled, evidence: [:]))
        XCTAssertEqual(model.status(of: node), .available)
        XCTAssertNil(model.state.nodes[node.id])
    }

    func testMixedBossPromotesOnlyTheSpotOnConcept() throws {
        let now = Date(timeIntervalSince1970: 1_785_000_000)
        var original = ProgressState()
        for concept in [Concept.showdown, .potMath, .position, .combos] {
            original.updateRecord(for: concept) {
                $0.tier = .proficient
                $0.correct = 10
                $0.total = 10
                $0.proficientAt = now.addingTimeInterval(-86400)
            }
        }
        // Position's third step is passed, so the challenge's third step deals it at
        // Sharp and can master it (D53).
        original.nodes["u1-position.3"] = NodeRecord(cleared: true, attempts: 1)
        try store.save(original)
        let model = ProgressionModel(store: store)
        let boss = try XCTUnwrap(Curriculum.node(id: "u1-boss.3"))
        let scheduled = Curriculum.sessionConcepts(for: boss, seed: 2)
        var evidence: [Concept: SessionEvidence] = [:]
        for concept in scheduled {
            let exact = concept == .position
            model.record(concept: concept, band: exact ? .spotOn : .close, now: now)
            evidence[concept, default: SessionEvidence()].record(spotOn: exact)
        }

        XCTAssertTrue(model.completeNode(boss, scheduled: scheduled,
                                         evidence: evidence, now: now))
        XCTAssertEqual(model.record(for: .position).tier, .mastered)
        XCTAssertEqual(model.record(for: .potMath).tier, .proficient)
        XCTAssertEqual(model.record(for: .showdown).tier, .proficient)
        XCTAssertEqual(model.record(for: .combos).tier, .proficient)
    }

    func testCompleteWalkthroughPersistsOnlyMissReset() throws {
        var original = ProgressState()
        original.updateRecord(for: .outs) {
            $0.correct = 2; $0.total = 10; $0.consecutiveMisses = 8
            let due = Date(timeIntervalSince1970: 1_785_000_000)
            $0.review = ReviewState(stability: 5, difficulty: 5,
                                    lastReview: due.addingTimeInterval(-86_400),
                                    due: due, reps: 1)
        }
        try store.save(original)
        let model = ProgressionModel(store: store)
        let before = model.record(for: .outs)

        model.completeWalkthrough(concept: .outs)

        let after = model.record(for: .outs)
        XCTAssertEqual(after.consecutiveMisses, 0)
        XCTAssertEqual(after.correct, before.correct)
        XCTAssertEqual(after.total, before.total)
        XCTAssertEqual(after.review, before.review)
        XCTAssertTrue(model.state.answers.isEmpty)
        XCTAssertEqual(ProgressionModel(store: store).record(for: .outs), after)
    }

    func testInterruptedBossAnswerChangesRestartSeedAndShuffledPrefix() throws {
        let boss = try XCTUnwrap(Curriculum.node(id: "u1-boss"))
        let beforeSeed = NodeSessionSeed.make(nodeID: boss.id,
                                              conceptTotals: [10, 0, 0, 0])
        // The frozen order below is the original four-skill mix.
        let before = Curriculum.sessionConcepts(for: boss, seed: beforeSeed, format: 1)
        XCTAssertEqual(before, [.potMath, .position, .combos,
                                .showdown, .position, .combos])
        let answered = try XCTUnwrap(before.first)
        let concepts = Curriculum.concepts(of: boss)
        let afterTotals = concepts.map { concept in
            concept == answered ? 1 + (concept == .showdown ? 10 : 0)
                                : (concept == .showdown ? 10 : 0)
        }
        let afterSeed = NodeSessionSeed.make(nodeID: boss.id, conceptTotals: afterTotals)
        let after = Curriculum.sessionConcepts(for: boss, seed: afterSeed, format: 1)

        XCTAssertNotEqual(beforeSeed, afterSeed)
        XCTAssertNotEqual(Array(before.prefix(3)), Array(after.prefix(3)),
                          "Restarting after a committed prefix must not expose the same prefix")
    }

    func testCommittedFinalAnswerPersistsBeforeNodeCompletion() throws {
        let model = ProgressionModel(store: store)
        let node = try XCTUnwrap(Curriculum.node(id: "u1-showdown"))
        let scheduled = Curriculum.sessionConcepts(for: node)

        model.record(concept: .showdown, band: .spotOn)

        XCTAssertEqual(ProgressionModel(store: store).record(for: .showdown).total, 1)
        XCTAssertEqual(model.status(of: node), .available)
        XCTAssertNil(model.state.nodes[node.id])

        XCTAssertFalse(model.completeNode(node, scheduled: scheduled,
                                          evidence: [.showdown: SessionEvidence(
                                            attempted: 1, spotOn: 1)]))
        XCTAssertEqual(model.status(of: node), .available)
    }

    // MARK: - help that shows a question's calculation (issue 04)

    private func showdownAnswer(seed: UInt64, index: Int) throws -> (Data, Data, GradeBand) {
        let spot = ShowdownSpotGenerator.spot(baseSeed: seed, index: index)
        let winner = gradeShowdown(answer: 0, spot: spot).winner
        let band = gradeShowdown(answer: winner, spot: spot).band
        return (try JSONEncoder().encode(SavedDrillInput.integer(winner)),
                try JSONEncoder().encode(SavedDrillReveal(band: band.rawValue)), band)
    }

    func testRoundHelpIsPracticeWithoutAccuracyScheduleOrTiming() throws {
        let now = Date(timeIntervalSince1970: 1_785_000_000)
        let model = ProgressionModel(store: store)
        let epoch = model.epoch
        XCTAssertTrue(model.beginRound(concept: .showdown, seed: 77, roundID: "r",
                                       expectedEpoch: epoch))
        XCTAssertTrue(model.advanceRoundIntroduction(roundID: "r", skip: false,
                                                     expectedEpoch: epoch))
        XCTAssertFalse(model.markHelpUsed(.round, sessionID: "r", ordinal: 0,
                                          expectedEpoch: epoch),
                       "the guided together step is never marked")
        XCTAssertTrue(model.advanceRoundIntroduction(roundID: "r", skip: true,
                                                     expectedEpoch: epoch))
        XCTAssertTrue(model.markHelpUsed(.round, sessionID: "r", ordinal: 0, expectedEpoch: epoch))
        XCTAssertTrue(model.markHelpUsed(.round, sessionID: "r", ordinal: 0, expectedEpoch: epoch))
        XCTAssertTrue(ProgressionModel(store: store).helpUsed(.round, sessionID: "r", ordinal: 0))

        // The screen forgets the flag; the stored help still decides.
        let (input, reveal, band) = try showdownAnswer(seed: 77, index: 2)
        XCTAssertEqual(band, .spotOn)
        XCTAssertTrue(model.commitRoundAnswer(roundID: "r", attemptID: "a", ordinal: 0,
            band: band, language: "ko", assisted: false, input: input, reveal: reveal,
            eligibleSeconds: 3, now: now, expectedEpoch: epoch))
        XCTAssertTrue(model.commitRoundAnswer(roundID: "r", attemptID: "a", ordinal: 0,
            band: band, language: "ko", assisted: false, input: input, reveal: reveal,
            eligibleSeconds: 3, now: now, expectedEpoch: epoch))

        let relaunched = ProgressionModel(store: store)
        XCTAssertEqual(relaunched.record(for: .showdown), ConceptRecord())
        XCTAssertEqual(relaunched.state.dailySummaries.count, 1)
        XCTAssertEqual(relaunched.state.dailySummaries.first?.key.assisted, true)
        XCTAssertEqual(relaunched.state.dailySummaries.first?.exact, 1)
        XCTAssertEqual(relaunched.state.dailySummaries.first?.eligibleCorrectCount, 0)
        XCTAssertEqual(relaunched.state.activeRound?.answers.first?.isAssisted, true)
        XCTAssertEqual(relaunched.state.streak.current, 1)
        XCTAssertEqual(relaunched.seedCount(for: .showdown), 1)
        XCTAssertFalse(model.markHelpUsed(.round, sessionID: "r", ordinal: 0, expectedEpoch: epoch),
                       "help after the answer changes nothing")

        XCTAssertTrue(model.nextRoundQuestion(roundID: "r", afterOrdinal: 0, expectedEpoch: epoch))
        XCTAssertNil(model.state.activeRound?.helpOrdinal)
        let (input2, reveal2, band2) = try showdownAnswer(seed: 77, index: 3)
        XCTAssertTrue(model.commitRoundAnswer(roundID: "r", attemptID: "b", ordinal: 1,
            band: band2, language: "ko", assisted: false, input: input2, reveal: reveal2,
            now: now, expectedEpoch: epoch))
        XCTAssertEqual(model.record(for: .showdown).total, 1)
        XCTAssertNil(model.state.activeRound?.answers.last?.assisted)
    }

    func testReviewHelpLeavesTheConceptDue() throws {
        let yesterday = Date().addingTimeInterval(-86_400)
        var initial = ProgressState()
        let record = ConceptRecord(
            review: ReviewState(stability: 1, difficulty: 5,
                lastReview: yesterday.addingTimeInterval(-86_400),
                due: yesterday, reps: 1), correct: 1, total: 1)
        initial.concepts[Concept.showdown.rawValue] = record
        try store.save(initial)
        let model = ProgressionModel(store: store)
        let epoch = model.epoch
        XCTAssertTrue(model.beginReviewSession(seed: 17, expectedEpoch: epoch))
        let id = try XCTUnwrap(model.state.activeReviewSession?.id)
        XCTAssertTrue(model.markHelpUsed(.review, sessionID: id, ordinal: 0, expectedEpoch: epoch))
        let (input, reveal, band) = try showdownAnswer(seed: 17, index: 2)
        XCTAssertTrue(model.commitReviewAnswer(sessionID: id, attemptID: "rv", ordinal: 0,
            band: band, input: input, reveal: reveal, language: .english,
            expectedEpoch: epoch))

        XCTAssertEqual(model.record(for: .showdown), record)
        XCTAssertEqual(model.dueConcepts(), [.showdown])
        XCTAssertEqual(model.state.activeReviewSession?.answers.first?.answer.isAssisted, true)
        XCTAssertEqual(model.state.streak.current, 1)
        XCTAssertEqual(model.seedCount(for: .showdown), 2)
    }

    func testLessonWithHelpClearsButDoesNotReachProficient() throws {
        var initial = ProgressState()
        initial.updateRecord(for: .showdown) { $0.correct = 10; $0.total = 10; $0.tier = .familiar }
        try store.save(initial)
        let model = ProgressionModel(store: store)
        let epoch = model.epoch
        let node = try XCTUnwrap(Curriculum.node(id: "u1-showdown"))
        XCTAssertTrue(model.beginNodeSession(node, seed: 5, expectedEpoch: epoch))
        let session = try XCTUnwrap(model.state.activeNodeSession)
        XCTAssertEqual(session.phase, .question)
        for ordinal in session.scheduledConcepts.indices {
            if ordinal == 0 {
                XCTAssertTrue(model.markHelpUsed(.lesson, sessionID: session.id,
                                                 ordinal: 0, expectedEpoch: epoch))
            }
            let (input, reveal, band) = try showdownAnswer(seed: 5, index: ordinal + 2)
            XCTAssertTrue(model.commitNodeAnswer(sessionID: session.id,
                attemptID: "n\(ordinal)", ordinal: ordinal, band: band,
                input: input, reveal: reveal, language: .korean, expectedEpoch: epoch))
            XCTAssertTrue(model.nextNodeQuestion(sessionID: session.id,
                afterOrdinal: ordinal, expectedEpoch: epoch))
        }
        XCTAssertEqual(model.status(of: node), .cleared)
        XCTAssertEqual(model.record(for: .showdown).total, 10 + session.scheduledConcepts.count - 1)
        XCTAssertEqual(model.record(for: .showdown).tier, .familiar)
    }

    func testFirstVisitLessonIsThreeQuestionsAndTheFirstIsSavedAsHelped() throws {
        let model = ProgressionModel(store: store)
        let epoch = model.epoch
        let node = try XCTUnwrap(Curriculum.node(id: "u1-showdown"))
        XCTAssertTrue(model.beginNodeSession(node, seed: 5, expectedEpoch: epoch))
        let session = try XCTUnwrap(model.state.activeNodeSession)
        XCTAssertEqual(session.phase, .show)
        XCTAssertEqual(session.formatVersion, 2)
        XCTAssertEqual(session.scheduledConcepts.count, 3)
        XCTAssertTrue(model.advanceNodeTeaching(sessionID: session.id, skip: false, expectedEpoch: epoch))
        XCTAssertEqual(model.state.activeNodeSession?.phase, .together)
        XCTAssertNil(model.state.activeNodeSession?.helpOrdinal)
        XCTAssertTrue(model.advanceNodeTeaching(sessionID: session.id, skip: false, expectedEpoch: epoch))
        XCTAssertEqual(model.state.activeNodeSession?.phase, .question)
        XCTAssertEqual(model.state.activeNodeSession?.helpOrdinal, 0)
        for ordinal in 0..<3 {
            let (input, reveal, band) = try showdownAnswer(seed: 5, index: ordinal + 2)
            XCTAssertTrue(model.commitNodeAnswer(sessionID: session.id, attemptID: "g\(ordinal)",
                ordinal: ordinal, band: band, input: input, reveal: reveal,
                language: .korean, expectedEpoch: epoch))
            XCTAssertTrue(model.nextNodeQuestion(sessionID: session.id, afterOrdinal: ordinal,
                                                 expectedEpoch: epoch))
        }
        XCTAssertEqual(model.state.activeNodeSession?.answers.map(\.answer.isAssisted), [true, false, false])
        XCTAssertEqual(model.status(of: node), .cleared)
        XCTAssertEqual(model.record(for: .showdown).total, 2, "Only the two answered alone are graded")
    }

    func testSkippingTheWalkthroughLeavesEveryQuestionUnaided() throws {
        let model = ProgressionModel(store: store)
        let epoch = model.epoch
        let node = try XCTUnwrap(Curriculum.node(id: "u1-showdown"))
        XCTAssertTrue(model.beginNodeSession(node, seed: 5, expectedEpoch: epoch))
        let id = try XCTUnwrap(model.state.activeNodeSession?.id)
        XCTAssertTrue(model.advanceNodeTeaching(sessionID: id, skip: true, expectedEpoch: epoch))
        XCTAssertEqual(model.state.activeNodeSession?.phase, .question)
        XCTAssertNil(model.state.activeNodeSession?.helpOrdinal)
    }

    /// Plays one whole lesson with the walkthrough skipped. `miss` answers every
    /// question off target; otherwise each answer is the correct one.
    private func playLesson(_ model: ProgressionModel, _ nodeID: String, miss: Bool,
                            missing: Set<Int> = [], tag: String, leaveSummary: Bool = true) throws {
        let epoch = model.epoch
        let node = try XCTUnwrap(Curriculum.node(id: nodeID))
        XCTAssertTrue(model.beginNodeSession(node, seed: 5, expectedEpoch: epoch))
        var session = try XCTUnwrap(model.state.activeNodeSession)
        if session.phase == .show {
            XCTAssertTrue(model.advanceNodeTeaching(sessionID: session.id, skip: true, expectedEpoch: epoch))
            session = try XCTUnwrap(model.state.activeNodeSession)
        }
        for ordinal in 0..<session.scheduledConcepts.count {
            var (input, reveal, band) = try showdownAnswer(seed: 5, index: ordinal + 2)
            if miss || missing.contains(ordinal) {
                let spot = ShowdownSpotGenerator.spot(baseSeed: 5, index: ordinal + 2)
                let wrong = try XCTUnwrap((0...2).first { gradeShowdown(answer: $0, spot: spot).band != .spotOn })
                band = gradeShowdown(answer: wrong, spot: spot).band
                input = try JSONEncoder().encode(SavedDrillInput.integer(wrong))
                reveal = try JSONEncoder().encode(SavedDrillReveal(band: band.rawValue))
            }
            XCTAssertTrue(model.commitNodeAnswer(sessionID: session.id, attemptID: "\(tag)\(ordinal)",
                ordinal: ordinal, band: band, input: input, reveal: reveal,
                language: .korean, expectedEpoch: epoch))
            XCTAssertTrue(model.nextNodeQuestion(sessionID: session.id, afterOrdinal: ordinal,
                                                 expectedEpoch: epoch))
        }
        guard leaveSummary else { return }
        XCTAssertTrue(model.dismissFinishedNodeSession(sessionID: session.id, expectedEpoch: epoch))
    }

    /// Closing a summary with ✕ left the finished session saved, and every other lesson
    /// then opened on "You have a lesson in progress" with nothing left to play.
    func testAFinishedLessonDoesNotHoldTheSlotForAnotherLesson() throws {
        let model = ProgressionModel(store: store)
        try playLesson(model, "u1-showdown", miss: false, tag: "a", leaveSummary: false)
        XCTAssertEqual(model.state.activeNodeSession?.phase, .finished)
        let answers = model.state.record(for: .showdown).total
        let next = try XCTUnwrap(Curriculum.node(id: "u1-position"))
        XCTAssertTrue(model.beginNodeSession(next, seed: 5, expectedEpoch: model.epoch))
        XCTAssertEqual(model.state.activeNodeSession?.nodeID, "u1-position")
        XCTAssertEqual(model.state.record(for: .showdown).total, answers, "The finished lesson's answers stay")
    }

    /// D52: Learn follows the learner. A lesson closed under the pass mark stays marked,
    /// and so does one started out of order, across a relaunch.
    func testStartingALessonIsRememberedForTheLearnMark() throws {
        let model = ProgressionModel(store: store)
        try playLesson(model, "u1-showdown", miss: true, tag: "m")
        XCTAssertNil(model.state.activeNodeSession)
        XCTAssertEqual(model.state.lastNodeID, "u1-showdown")
        XCTAssertEqual(model.markedLesson, .next(try XCTUnwrap(Curriculum.node(id: "u1-showdown"))),
                       "Not Hold'em basics: the learner already chose a lesson")

        let outs = try XCTUnwrap(Curriculum.node(id: "u2-outs"))
        XCTAssertTrue(model.beginNodeSession(outs, seed: 5, expectedEpoch: model.epoch))
        XCTAssertTrue(model.abandonNodeSession(expectedEpoch: model.epoch))
        XCTAssertEqual(ProgressionModel(store: store).markedLesson, .next(outs))
    }

    func testAnUnfinishedLessonStillHoldsTheSlot() throws {
        let model = ProgressionModel(store: store)
        let first = try XCTUnwrap(Curriculum.node(id: "u1-showdown"))
        XCTAssertTrue(model.beginNodeSession(first, seed: 5, expectedEpoch: model.epoch))
        let next = try XCTUnwrap(Curriculum.node(id: "u1-position"))
        XCTAssertFalse(model.beginNodeSession(next, seed: 5, expectedEpoch: model.epoch))
        XCTAssertEqual(model.state.activeNodeSession?.nodeID, "u1-showdown")
    }

    /// The 90% range is hidden below "Plays sometimes", so the app saves the estimate
    /// without a calibration record. The reveal bytes still carry the range.
    func testAnEstimateSavedWithoutACalibrationRecordSurvivesAReload() throws {
        let model = ProgressionModel(store: store)
        let epoch = model.epoch
        XCTAssertTrue(model.setPlacement(report: .playRegularly, answers: [:], skipped: true,
                                         expectedEpoch: epoch))
        let node = try XCTUnwrap(Curriculum.node(id: "u2-equitySense"))
        XCTAssertTrue(model.beginNodeSession(node, seed: 5, expectedEpoch: epoch))
        var session = try XCTUnwrap(model.state.activeNodeSession)
        if session.phase == .show {
            XCTAssertTrue(model.advanceNodeTeaching(sessionID: session.id, skip: true, expectedEpoch: epoch))
            session = try XCTUnwrap(model.state.activeNodeSession)
        }
        let result = gradeEquitySense(estimate: Estimate(point: 50, lo: 40, hi: 60),
            spot: EquitySenseSpotGenerator.spot(baseSeed: 5, index: 2))
        let input = try JSONEncoder().encode(SavedDrillInput.interval(point: 50, lo: 40, hi: 60))
        let reveal = try JSONEncoder().encode(SavedDrillReveal(
            band: result.band.rawValue, interval: result.intervalAnswer))
        XCTAssertTrue(model.commitNodeAnswer(sessionID: session.id, attemptID: "estimate",
            ordinal: 0, band: result.band, input: input, reveal: reveal,
            language: .korean, interval: nil, expectedEpoch: epoch))
        XCTAssertNil(model.calibrationHitRate)

        let reloaded = ProgressionModel(store: store)
        XCTAssertEqual(reloaded.state.activeNodeSession?.answers.count, 1)
        XCTAssertNil(reloaded.calibrationHitRate)
    }

    func testALearnerWhoPlaysSometimesAnswersTheFirstQuestionAlone() throws {
        let model = ProgressionModel(store: store)
        let epoch = model.epoch
        XCTAssertTrue(model.setPlacement(report: .playRegularly, answers: [:], skipped: true,
                                         expectedEpoch: epoch))
        let node = try XCTUnwrap(Curriculum.node(id: "u1-showdown"))
        XCTAssertTrue(model.beginNodeSession(node, seed: 5, expectedEpoch: epoch))
        let id = try XCTUnwrap(model.state.activeNodeSession?.id)
        XCTAssertTrue(model.advanceNodeTeaching(sessionID: id, skip: false, expectedEpoch: epoch))
        XCTAssertTrue(model.advanceNodeTeaching(sessionID: id, skip: false, expectedEpoch: epoch))
        XCTAssertEqual(model.state.activeNodeSession?.phase, .question)
        XCTAssertNil(model.state.activeNodeSession?.helpOrdinal)
    }

    func testTwoRoughLessonsBringTheHintBackUntilALessonGoesBetter() throws {
        let model = ProgressionModel(store: store)
        XCTAssertTrue(model.setPlacement(report: .playRegularly, answers: [:], skipped: true,
                                         expectedEpoch: model.epoch))
        let node = try XCTUnwrap(Curriculum.node(id: "u1-showdown"))
        try playLesson(model, "u1-showdown", miss: true, tag: "a")
        XCTAssertEqual(model.state.lessonTrend, -1)
        XCTAssertTrue(model.beginNodeSession(node, seed: 5, expectedEpoch: model.epoch))
        XCTAssertNil(model.state.activeNodeSession?.helpOrdinal, "One rough lesson changes nothing")
        XCTAssertTrue(model.abandonNodeSession(expectedEpoch: model.epoch))
        try playLesson(model, "u1-showdown", miss: true, tag: "b")
        XCTAssertEqual(model.state.lessonTrend, -2)
        XCTAssertTrue(model.beginNodeSession(node, seed: 5, expectedEpoch: model.epoch))
        XCTAssertEqual(model.state.activeNodeSession?.phase, .question)
        XCTAssertEqual(model.state.activeNodeSession?.helpOrdinal, 0)
        XCTAssertTrue(model.abandonNodeSession(expectedEpoch: model.epoch))
        XCTAssertEqual(model.state.lessonTrend, -2, "Leaving a lesson is not a result")
        try playLesson(model, "u1-showdown", miss: false, tag: "c")
        XCTAssertEqual(model.state.lessonTrend, 1)
        XCTAssertTrue(model.beginNodeSession(node, seed: 5, expectedEpoch: model.epoch))
        XCTAssertNil(model.state.activeNodeSession?.helpOrdinal)
    }

    // MARK: - pass mark (owner, 2026-10-14)

    func testOneRightOfThreeLeavesTheLessonOpenWithItsBestScore() throws {
        let model = ProgressionModel(store: store)
        try playLesson(model, "u1-showdown", miss: false, missing: [1, 2], tag: "a")
        let node = try XCTUnwrap(Curriculum.node(id: "u1-showdown"))
        XCTAssertEqual(model.status(of: node), .available)
        XCTAssertEqual(model.nextNode?.id, "u1-showdown", "Today keeps suggesting it")
        XCTAssertEqual(model.state.nodes[node.id]?.attempts, 1)
        XCTAssertNil(model.state.nodes[node.id]?.clearedAt)
        XCTAssertEqual(model.state.nodes[node.id]?.best, LessonScore(right: 1, questions: 3))
        XCTAssertEqual(model.record(for: .showdown).total, 3, "Every answer still counts")
        XCTAssertEqual(ProgressionModel(store: store).state, model.state)
    }

    func testTwoRightOfThreePassesTheLesson() throws {
        let model = ProgressionModel(store: store)
        try playLesson(model, "u1-showdown", miss: false, missing: [2], tag: "a")
        let node = try XCTUnwrap(Curriculum.node(id: "u1-showdown"))
        XCTAssertEqual(model.status(of: node), .cleared)
        XCTAssertNotNil(model.state.nodes[node.id]?.clearedAt)
        XCTAssertEqual(model.state.nodes[node.id]?.best, LessonScore(right: 2, questions: 3))
    }

    func testFailingALaterRunKeepsTheEarlierPassAndBestScore() throws {
        let model = ProgressionModel(store: store)
        try playLesson(model, "u1-showdown", miss: false, missing: [2], tag: "a")
        try playLesson(model, "u1-showdown", miss: true, tag: "b")
        let node = try XCTUnwrap(Curriculum.node(id: "u1-showdown"))
        XCTAssertEqual(model.status(of: node), .cleared)
        XCTAssertEqual(model.state.nodes[node.id]?.attempts, 2)
        XCTAssertEqual(model.state.nodes[node.id]?.best, LessonScore(right: 2, questions: 3))
    }

    func testALessonClearedBeforeThePassMarkStaysCleared() throws {
        var initial = ProgressState()
        initial.nodes["u1-showdown"] = NodeRecord(cleared: true, clearedAt: Date(), attempts: 1)
        try store.save(initial)
        let model = ProgressionModel(store: store)
        try playLesson(model, "u1-showdown", miss: true, tag: "a")
        let node = try XCTUnwrap(Curriculum.node(id: "u1-showdown"))
        XCTAssertEqual(model.status(of: node), .cleared)
        XCTAssertEqual(model.state.nodes[node.id]?.best, LessonScore(right: 0, questions: 3))
    }

    func testBasicsLessonLeadsOnlyForANewPlayer() {
        let model = ProgressionModel(store: store)
        XCTAssertTrue(model.shouldSuggestBasicsLesson)
        XCTAssertTrue(model.setPlacement(report: .knowRules, answers: [:], skipped: true,
                                         expectedEpoch: model.epoch))
        XCTAssertFalse(model.shouldSuggestBasicsLesson)
        XCTAssertEqual(model.nextNode?.id, "u1-position")
    }

    func testLessonAnsweredOnlyWithHelpIsNotPassedAndWritesNoRecord() throws {
        let model = ProgressionModel(store: store)
        let epoch = model.epoch
        let node = try XCTUnwrap(Curriculum.node(id: "u1-showdown"))
        XCTAssertTrue(model.beginNodeSession(node, seed: 5, expectedEpoch: epoch))
        let id = try XCTUnwrap(model.state.activeNodeSession?.id)
        XCTAssertTrue(model.advanceNodeTeaching(sessionID: id, skip: true, expectedEpoch: epoch))
        let count = try XCTUnwrap(model.state.activeNodeSession?.scheduledConcepts.count)
        for ordinal in 0..<count {
            XCTAssertTrue(model.markHelpUsed(.lesson, sessionID: id, ordinal: ordinal,
                                             expectedEpoch: epoch))
            let (input, reveal, band) = try showdownAnswer(seed: 5, index: ordinal + 2)
            XCTAssertTrue(model.commitNodeAnswer(sessionID: id, attemptID: "h\(ordinal)",
                ordinal: ordinal, band: band, input: input, reveal: reveal,
                language: .korean, expectedEpoch: epoch))
            XCTAssertTrue(model.nextNodeQuestion(sessionID: id, afterOrdinal: ordinal,
                                                 expectedEpoch: epoch))
        }
        XCTAssertEqual(model.status(of: node), .available, "Help never counts as right")
        XCTAssertNil(model.state.concepts[Concept.showdown.rawValue])
        XCTAssertEqual(model.seedCount(for: .showdown), count)
    }

    func testSeedsMoveAfterHelpSoRestartingDealsANewSpot() throws {
        let node = try XCTUnwrap(Curriculum.node(id: "u1-showdown"))
        let model = ProgressionModel(store: store)
        let before = NodeSessionSeed.make(nodeID: node.id,
            conceptTotals: Curriculum.concepts(of: node).map { model.seedCount(for: $0) })
        model.record(concept: .showdown, band: .spotOn, attemptID: "x", mode: "path",
                     assisted: true)
        XCTAssertEqual(model.record(for: .showdown).total, 0)
        let after = NodeSessionSeed.make(nodeID: node.id,
            conceptTotals: Curriculum.concepts(of: node).map { model.seedCount(for: $0) })
        XCTAssertNotEqual(before, after)
    }

    /// "Skills at Strong" counts the curriculum's 14 skills only. Concepts kept for older
    /// saved progress (MDF, EV loss, retired drills) never inflate it.
    func testStrongCountUsesOnlyTheCurriculumSkills() throws {
        var state = ProgressState()
        for retired in [Concept.mdf, .evLoss, .hitFrequency, .rangeAdvantage] {
            state.concepts[retired.rawValue] = ConceptRecord(tier: .mastered, total: 4)
        }
        state.concepts[Concept.outs.rawValue] = ConceptRecord(tier: .proficient, total: 4)
        state.concepts[Concept.combos.rawValue] = ConceptRecord(tier: .mastered, total: 4)
        state.concepts[Concept.potMath.rawValue] = ConceptRecord(tier: .familiar, total: 4)
        try store.save(state)
        let model = ProgressionModel(store: store)
        XCTAssertEqual(model.masteredCount, 2)
    }

    private func withReadOnlyDirectory(_ body: () throws -> Void) throws {
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: dir.path)
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: dir.path)
        }
        try body()
    }
}
