import XCTest
import GlassTableEngine
@testable import GlassTableDrills

/// Each `progression.json` shape must load, validate, re-grade and survive a
/// save without losing a key. Fixtures were written by their corresponding builds. See
/// `Fixtures/Progression/README.md`.
final class ProgressionGoldenFileTests: XCTestCase {
    private var root: URL!
    private var dir: URL!

    override func setUpWithError() throws {
        root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("gt-golden-\(UUID().uuidString)")
        try freshDirectory()
    }
    override func tearDownWithError() throws {
        try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: dir.path)
        try? FileManager.default.removeItem(at: root)
    }

    /// One empty directory per loaded fixture, so backup counts never mix.
    private func freshDirectory() throws {
        dir = root.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    private static let fixtures = ["schema1-build3", "schema2-build16", "schema2-build22",
                                   "schema2-build30", "schema3-build34", "schema4-build35",
                                   "schema5-build37", "schema6-pair-retry",
                                   "schema7-pair-follow-up", "schema8-unit-a-reveal", "schema9-unit-b-draft",
                                   "schema10-course-review-correction", "schema11-table-course-drafts",
                                   "schema12-expanded-course", "schema13-elective-drafts",
                                   "schema14-mastery-review-draft", "schema15-spaced-review-draft",
                                   "schema16-journey-review-draft", "schema17-free-play-quest",
                                   "schema18-card-ownership-draft", "schema19-quick-game-knockouts",
                                   "schema20-review-history", "schema21-pair-evidence", "schema22-hidden-styles", "schema23-daily-hand",
                                   "schema24-revised-lesson-drafts", "schema24-break-even-fold"]

    private func fixture(_ name: String) throws -> Data {
        let url = try XCTUnwrap(Bundle.module.url(forResource: name, withExtension: "json",
                                                  subdirectory: "Fixtures/Progression"))
        return try Data(contentsOf: url)
    }

    private func store(with bytes: Data) throws -> ProgressionStore {
        let s = ProgressionStore(url: dir.appendingPathComponent("progress.json"))
        try bytes.write(to: s.url)
        return s
    }

    private func files(containing marker: String) throws -> [URL] {
        try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.contains(marker) }
    }

    func testCurrentSchemaVersionIsTwentyFour() {
        XCTAssertEqual(ProgressState.currentSchemaVersion, 24)
    }

    func testLessonDraftsResumeAndRetryUsingTheirSavedCatalogue() throws {
        let current = try fixture("schema24-revised-lesson-drafts")
        let file = try store(with: current)
        for version in [1, 2] {
            var json = try XCTUnwrap(JSONSerialization.jsonObject(with: current) as? [String: Any])
            var unit = try XCTUnwrap(json["unitA"] as? [String: Any])
            var tables = try XCTUnwrap(json["tableCourse"] as? [String: [String: Any]])
            unit["contentVersion"] = version
            tables["chips"]?["contentVersion"] = version
            json["unitA"] = unit
            json["tableCourse"] = tables
            json["schemaVersion"] = version == 1 ? 23 : 24
            let state = try file.importData(JSONSerialization.data(withJSONObject: json))
            var endings = try XCTUnwrap(state.unitA)
            let question = try XCTUnwrap(endings.activity)
            XCTAssertEqual(question.options(in: .english)[1],
                           version == 1 ? "River" : "The last player to bet wins")
            XCTAssertEqual(endings.selection, 1)
            XCTAssertTrue(endings.apply(.submit))
            XCTAssertTrue(endings.apply(.advance))
            XCTAssertEqual(endings.phase, .retry)
            XCTAssertEqual(endings.activity, question)

            var chips = try XCTUnwrap(state.progress(in: .chips))
            let chipQuestion = try XCTUnwrap(chips.activity)
            XCTAssertEqual(chipQuestion.choices(in: .english)[1],
                           version == 1 ? "92 chips" : "Stack 92 · pot 16")
            XCTAssertTrue(chips.apply(.submit))
            XCTAssertTrue(chips.apply(.advance))
            XCTAssertEqual(chips.phase, .retry)
            XCTAssertEqual(chips.activity, chipQuestion)
        }
    }

    func testSavedJourneyLessonKeepsItsBoardQuestionUntilTheNextLesson() throws {
        let bytes = try fixture("schema16-journey-review-draft")
        let file = try store(with: bytes)
        var progress = try XCTUnwrap(try file.importData(bytes).progress(in: .readHands))
        XCTAssertEqual(progress.lesson, .r2)
        while progress.phase == .lesson {
            let question = try XCTUnwrap(progress.activity)
            if let right = question.correctChoice {
                if question.id == "R2-03" {
                    XCTAssertEqual(question.choices(in: .english)[right], "Neither condition holds")
                }
                XCTAssertTrue(progress.apply(.select(right)))
                XCTAssertTrue(progress.apply(.submit))
            }
            XCTAssertTrue(progress.apply(.advance))
        }
        XCTAssertEqual(progress.phase, .results)
        XCTAssertTrue(progress.apply(.advance))
        XCTAssertEqual(progress.lesson, .r3)
        XCTAssertEqual(progress.contentVersion, 2)
        XCTAssertTrue(progress.isValid)
    }

    func testSchemaTwentyThreeDailyHandDaysRoundTripAndOlderFileRejectsThem() throws {
        let bytes = try fixture("schema23-daily-hand")
        let s = try store(with: bytes)
        guard case let .loaded(state) = s.load() else { return XCTFail("schema 23 must load") }
        XCTAssertEqual(state.dailyHandDays?.map(\.raw), ["2026-12-07", "2026-12-08", "2026-12-10"])
        XCTAssertTrue(state.solvedDailyHand(on: DayKey(raw: "2026-12-10")!))
        XCTAssertFalse(state.solvedDailyHand(on: DayKey(raw: "2026-12-09")!))
        XCTAssertEqual(try s.importData(bytes), state)
        XCTAssertEqual(try s.importData(s.exportData()), state)
        XCTAssertEqual(try files(containing: "schema-23-").map { try Data(contentsOf: $0) }, [bytes])
        let upgradedBytes = try Data(contentsOf: s.url)

        var invalid = state
        invalid.schemaVersion = 22
        XCTAssertThrowsError(try s.importData(JSONEncoder().encode(invalid)))
        XCTAssertEqual(try Data(contentsOf: s.url), upgradedBytes)
        // The same file saved as schema 22 cannot be read back either.
        try freshDirectory()
        let rolledBack = try store(with: JSONEncoder().encode(invalid))
        if case .loaded = rolledBack.load() { XCTFail("schema 22 must not carry dailyHandDays") }

        // A schema 22 file upgrades with its bytes copied first and no solved day.
        try freshDirectory()
        let previous = try fixture("schema22-hidden-styles")
        let upgraded = try store(with: previous)
        guard case let .loaded(old) = upgraded.load() else { return XCTFail("schema 22 must upgrade") }
        XCTAssertNil(old.dailyHandDays)
        XCTAssertEqual(old.schemaVersion, ProgressState.currentSchemaVersion)
        XCTAssertEqual(try files(containing: "schema-22-").map { try Data(contentsOf: $0) }, [previous])
    }

    func testSchemaTwentyTwoHiddenStylesRoundTripAndOlderFileRejectsThem() throws {
        let bytes = try fixture("schema22-hidden-styles")
        let s = try store(with: bytes)
        guard case let .loaded(state) = s.load() else { return XCTFail("schema 22 must load") }
        let table = try XCTUnwrap(state.tableState)
        XCTAssertTrue(table.hidesStyles)
        XCTAssertEqual(table.revealedSeats, [2])
        XCTAssertFalse(table.isStyleHidden(seat: 2))
        XCTAssertTrue(table.isStyleHidden(seat: 1))
        XCTAssertEqual(try s.importData(bytes), state)
        XCTAssertEqual(try s.importData(s.exportData()), state)
        XCTAssertEqual(try files(containing: "schema-22-").map { try Data(contentsOf: $0) }, [bytes])

        var invalid = state
        invalid.schemaVersion = 21
        XCTAssertThrowsError(try s.importData(JSONEncoder().encode(invalid)))

        // A schema 21 file upgrades with its bytes copied first and its styles shown.
        try freshDirectory()
        let previous = try fixture("schema21-pair-evidence")
        let upgraded = try store(with: previous)
        guard case .loaded = upgraded.load() else { return XCTFail("schema 21 must upgrade") }
        XCTAssertEqual(try files(containing: "schema-21-").map { try Data(contentsOf: $0) }, [previous])
    }

    func testSchemaTwentyKeepsReviewHistoryAndReplayReturnAndSchemaNineteenIsBackedUp() throws {
        guard case let .loaded(state) = try store(with: fixture("schema20-review-history")).load() else {
            return XCTFail("schema 20 must load")
        }
        XCTAssertEqual(state.reviewHistory?.count, 3)
        XCTAssertEqual(state.reviewHistory?.first?.reviewSkill, .privateCards)
        XCTAssertEqual(state.replayReturn, ReplayReturnPoint(sessionID: try XCTUnwrap(state.quickPlaySessions.first?.id), handID: "first-hand", page: 1))
        XCTAssertEqual(try files(containing: "schema-20-").map { try Data(contentsOf: $0) }, [try fixture("schema20-review-history")])

        try freshDirectory()
        let previous = try fixture("schema19-quick-game-knockouts")
        let s = try store(with: previous)
        guard case let .loaded(upgraded) = s.load() else { return XCTFail("schema 19 must load") }
        XCTAssertNil(upgraded.reviewHistory)
        XCTAssertNil(upgraded.replayReturn)
        XCTAssertNil(upgraded.reviewOpenAtUpgrade)
        XCTAssertEqual(try files(containing: "schema-19-").map { try Data(contentsOf: $0) }, [previous])

        try freshDirectory()
        guard case let .loaded(open) = try store(with: fixture("schema16-journey-review-draft")).load(),
              let review = open.courseReview else { return XCTFail("schema 16 must load with its review") }
        XCTAssertEqual(open.reviewOpenAtUpgrade, review.seed, "a review open at the upgrade keeps its results")

        var invalid = state
        invalid.replayReturn = ReplayReturnPoint(sessionID: "s", handID: "", page: 1)
        try freshDirectory()
        XCTAssertThrowsError(try store(with: Data()).importData(JSONEncoder().encode(invalid)))
    }

    func testSchemaEighteenCannotContainKnockoutObservations() throws {
        let observation = PracticeHandObservation(handID: "knockout", day: "2026-12-01",
            rulesVersion: PracticeTableState.knockoutRulesVersion,
            voluntarilyEntered: true, raisedPreflop: false)
        let invalid = ProgressState(schemaVersion: 18, recentHands: [observation])
        let bytes = try JSONEncoder().encode(invalid)
        let store = try store(with: bytes)
        XCTAssertThrowsError(try store.importData(bytes))
        XCTAssertEqual(try Data(contentsOf: store.url), bytes)
        XCTAssertTrue(try files(containing: "schema-18-").isEmpty)
    }

    func testUpgradeArchivesALegacyTerminalQuickGameOnceAndBacksUpOriginal() throws {
        var table = PracticeTableState(seed: 31, styles: [.station], handID: "legacy-final",
                                       startingStack: 40, handLimit: 1)
        try table.advanceBots()
        while table.review == nil {
            try table.apply(table.legalActions.contains(.call) ? .call : .check,
                            actionID: "legacy-\(table.events.count)")
            try table.advanceBots()
        }
        var previous = ProgressState(schemaVersion: 18, tableState: table)
        previous.captureQuickPlay(table)
        let archiveID = try XCTUnwrap(previous.activeQuickPlaySessionID)
        let bytes = try JSONEncoder().encode(previous)
        let store = try store(with: bytes)
        guard case let .loaded(upgraded) = store.load() else { return XCTFail("schema 18 must load") }
        XCTAssertEqual(upgraded.tableState, table)
        XCTAssertNil(upgraded.activeQuickPlaySessionID)
        XCTAssertEqual(upgraded.quickPlaySessions.map(\.id), [archiveID])
        XCTAssertEqual(upgraded.quickPlaySessions.first?.hands, [table])
        XCTAssertNotNil(upgraded.quickPlaySessions.first?.endReason)
        XCTAssertEqual(try files(containing: "schema-18-").map { try Data(contentsOf: $0) }, [bytes])
        guard case let .loaded(reloaded) = store.load() else { return XCTFail("upgraded game must load") }
        XCTAssertEqual(reloaded, upgraded)
    }

    func testUpgradeArchivesLegacyFinishedTableBeyondTheOriginalArchiveLimit() throws {
        var table = PracticeTableState(seed: 31, styles: [.station], handID: "legacy-0", handLimit: 101)
        for hand in 0..<101 {
            try table.advanceBots()
            while table.review == nil {
                try table.apply(table.legalActions.contains(.fold) ? .fold : .check,
                                actionID: "legacy-action-\(table.events.count)")
                try table.advanceBots()
            }
            if table.isGameOver { break }
            try table.nextHand(handID: "legacy-\(hand + 1)")
        }
        XCTAssertTrue(table.isGameOver)
        let bytes = try JSONEncoder().encode(ProgressState(schemaVersion: 18, tableState: table))
        let store = try store(with: bytes)
        guard case let .loaded(upgraded) = store.load() else { return XCTFail("legacy table must still load") }
        XCTAssertEqual(upgraded.tableState, table)
        XCTAssertEqual(upgraded.quickPlaySessions.first?.hands, [table])
        XCTAssertEqual(upgraded.finishedQuickPlaySession, upgraded.quickPlaySessions.first)
        XCTAssertEqual(try files(containing: "schema-18-").map { try Data(contentsOf: $0) }, [bytes])
        var replaced = upgraded
        replaced.finishQuickPlay(table)
        let next = PracticeTableState(seed: 42, startingStack: 40, handLimit: 10, knockouts: true)
        replaced.tableState = next
        replaced.saveQuickPlaySnapshot(next)
        try store.save(replaced)
        guard case let .loaded(reopened) = store.load() else { return XCTFail("replacement must load") }
        XCTAssertEqual(reopened.tableState, next)
        XCTAssertEqual(reopened.quickPlaySessions.first?.hands, [table])
    }

    func testArchiveBackfillSkipsAnOtherwiseReadableSaveNearTheFileLimit() throws {
        let id = String(repeating: "h", count: 6_000_000)
        var table = PracticeTableState(seed: 97, styles: [.tag], handID: id,
                                       startingStack: 40, handLimit: 1)
        try table.apply(.fold, actionID: "fold")
        let previous = ProgressState(schemaVersion: 18, tableState: table)
        let bytes = try JSONEncoder().encode(previous)
        XCTAssertLessThan(bytes.count, ProgressionStore.maximumFileBytes)
        let store = try store(with: bytes)
        guard case let .loaded(upgraded) = store.load() else { return XCTFail("legacy table must load") }
        XCTAssertEqual(upgraded.tableState, table)
        XCTAssertTrue(upgraded.quickPlaySessions.isEmpty)
        XCTAssertEqual(upgraded.finishedQuickPlaySession?.hands, [table])
    }

    func testArchiveBackfillKeepsEverySavedGameAtTheRetentionLimit() throws {
        func settledTable(_ id: String) throws -> PracticeTableState {
            var table = PracticeTableState(seed: 97, styles: [.tag], handID: id,
                                           startingStack: 40, handLimit: 1)
            try table.apply(.fold, actionID: "fold")
            return table
        }

        var state = ProgressState(schemaVersion: 18)
        for game in 0..<ProgressState.quickPlayCompletedSessionCap {
            let table = try settledTable("game-\(game)")
            state.tableState = table
            state.saveQuickPlaySnapshot(table)
        }
        let terminal = try settledTable("old-open-final")
        state.tableState = terminal
        state.captureQuickPlay(terminal)
        let bytes = try JSONEncoder().encode(state)
        let store = try store(with: bytes)
        guard case let .loaded(upgraded) = store.load() else { return XCTFail("legacy table must load") }
        XCTAssertEqual(upgraded.quickPlaySessions, state.quickPlaySessions)
        XCTAssertEqual(upgraded.finishedQuickPlaySession?.hands, [terminal])
        XCTAssertEqual(upgraded.finishedQuickPlaySession?.endReason, .completed)
    }

    /// Build 43 graded a fold in an exact tie as wrong. Its files must still open, and the
    /// answer now counts as right, because the reason beside it says either choice is.
    func testAFoldInAnExactTieGradedWrongByAnEarlierBuildStillLoadsAndCountsAsRight() throws {
        let bytes = try fixture("schema24-break-even-fold")
        XCTAssertEqual(String(decoding: bytes, as: UTF8.self).components(separatedBy: "\"band\":\"off\",\"input\"").count - 1, 3,
                       "the file holds three folds graded wrong")
        let s = try store(with: bytes)
        guard case let .loaded(state) = s.load() else { return XCTFail("a build 43 file must load") }
        XCTAssertEqual(try s.importData(bytes), state)
        XCTAssertEqual(try Data(contentsOf: s.url), bytes, "opening a file does not rewrite it")

        let round = try XCTUnwrap(state.activeRound)
        let lesson = try XCTUnwrap(state.activeNodeSession)
        let review = try XCTUnwrap(state.activeReviewSession)
        let answers = round.answers + (lesson.answers + review.answers).map(\.answer)
        XCTAssertEqual(answers.count, 7)
        for answer in answers {
            XCTAssertEqual(answer.countedBand, .spotOn, answer.attemptID)
            XCTAssertEqual(try JSONDecoder().decode(SavedDrillReveal.self, from: answer.reveal).band, answer.band, answer.attemptID)
        }
        // Without a fixed key order the same file opened as another state now and then.
        XCTAssertEqual(answers.filter { String(decoding: $0.reveal, as: UTF8.self) == #"{"band":"spotOn","version":1}"# }.count, 6,
                       "the three credited answers are written with their keys in order, like three of the others")
        XCTAssertEqual(state.answers.filter { !$0.correct }.count, 3, "the log keeps what was recorded")
    }

    /// The same for the question done together, and only for an exact tie.
    func testOnlyAnExactTieIsCreditedWhenAFileIsOpened() throws {
        func guided(seed: UInt64, calls: Bool, band: GradeBand) throws -> Data {
            var round = PracticeRound(id: "r", concept: Concept.callFold.rawValue, seed: seed, introPhase: .together)
            round.guidedAnswer = RoundAnswer(attemptID: "guided:r", ordinal: 0, band: band, submittedAt: Date(timeIntervalSince1970: 1_797_000_000),
                                             input: try JSONEncoder().encode(SavedDrillInput.boolean(calls)),
                                             reveal: try JSONEncoder().encode(SavedDrillReveal(band: band.rawValue)))
            var state = ProgressState()
            state.activeRound = round
            return try JSONEncoder().encode(state)
        }
        let s = ProgressionStore(url: dir.appendingPathComponent("progress.json"))
        XCTAssertTrue(CallFoldSpotGenerator.spot(baseSeed: 521, index: 1).breaksEven)
        let credited = try s.importData(guided(seed: 521, calls: false, band: .off))
        XCTAssertEqual(credited.activeRound?.guidedAnswer?.band, GradeBand.spotOn.rawValue)

        let clear = CallFoldSpotGenerator.spot(baseSeed: 1, index: 1)
        XCTAssertFalse(clear.breaksEven)
        let missed = try s.importData(guided(seed: 1, calls: !clear.correctIsCall, band: .off))
        XCTAssertEqual(missed.activeRound?.guidedAnswer?.band, GradeBand.off.rawValue)
        XCTAssertThrowsError(try s.importData(guided(seed: 1, calls: !clear.correctIsCall, band: .spotOn)))
        XCTAssertThrowsError(try s.importData(guided(seed: 1, calls: clear.correctIsCall, band: .off)))
    }

    /// A lesson's score is recorded with its last answer, and its last page counts the
    /// answers again. When one of them is credited, the two must still agree.
    func testALessonStillOnItsLastPageGetsItsScoreCountedAgain() throws {
        let node = try XCTUnwrap(Curriculum.node(id: "u2-callFold.2"))
        let concepts = Curriculum.sessionConcepts(for: node, seed: 338).map(\.rawValue)
        let done = Date(timeIntervalSince1970: 1_797_000_000), before = done.addingTimeInterval(-86_400)
        let required = PassMark.required(questions: concepts.count)
        func score(_ right: Int) -> LessonScore { LessonScore(right: right, questions: concepts.count) }
        /// Folds in the exact tie of the first deal, then gives `right` right answers and misses the rest.
        func opened(right: Int, phase: NodeSessionSnapshot.Phase, record: NodeRecord) throws -> NodeRecord {
            var session = NodeSessionSnapshot(id: "l", nodeID: node.id, seed: 338, scheduledConcepts: concepts,
                                              phase: phase, formatVersion: Curriculum.sessionFormat)
            session.ordinal = concepts.count - 1
            session.answers = try concepts.enumerated().map { ordinal, concept in
                let spot = CallFoldSpotGenerator.spot(baseSeed: 338, index: ordinal + 2, level: .apply)
                XCTAssertEqual(spot.breaksEven, ordinal == 0)
                let hit = (1...max(1, right)).contains(ordinal) && right > 0
                let band = hit ? GradeBand.spotOn : .off
                return NodeGradedAnswer(concept: concept, answer: RoundAnswer(
                    attemptID: "node:l:\(ordinal)", ordinal: ordinal, band: band, submittedAt: done,
                    input: try JSONEncoder().encode(SavedDrillInput.boolean(ordinal > 0 && spot.correctIsCall == hit)),
                    reveal: try JSONEncoder().encode(SavedDrillReveal(band: band.rawValue))))
            }
            var state = ProgressState()
            state.activeNodeSession = session
            state.nodes[node.id] = record
            let back = try ProgressionStore(url: dir.appendingPathComponent("progress.json"))
                .importData(try JSONEncoder().encode(state))
            let counted = try XCTUnwrap(back.activeNodeSession).answers.filter { $0.answer.countedBand == .spotOn }.count
            XCTAssertEqual(counted, right + 1, "the fold in the tie counts")
            return try XCTUnwrap(back.nodes[node.id])
        }
        for phase in [NodeSessionSnapshot.Phase.reveal, .finished] {
            XCTAssertEqual(try opened(right: required - 1, phase: phase, record: NodeRecord(attempts: 1, best: score(required - 1))),
                           NodeRecord(cleared: true, clearedAt: done, attempts: 1, best: score(required)))
            XCTAssertEqual(try opened(right: 0, phase: phase, record: NodeRecord(attempts: 1, best: score(0))),
                           NodeRecord(attempts: 1, best: score(1)), "still short of the pass mark")
            let passed = NodeRecord(cleared: true, clearedAt: before, attempts: 2, best: score(concepts.count))
            XCTAssertEqual(try opened(right: required - 1, phase: phase, record: passed), passed, "an earlier, better pass stays")
        }
    }

    func testEveryFixtureLoadsValidatesRoundTripsAndRegrades() throws {
        for name in Self.fixtures {
            try freshDirectory()
            let original = try fixture(name)
            let s = try store(with: original)
            guard case let .loaded(state) = s.load() else {
                XCTFail("\(name) must load"); continue
            }
            XCTAssertEqual(state.schemaVersion, ProgressState.currentSchemaVersion, name)

            // The import path validates with re-grading on, exactly like a disk load.
            XCTAssertNoThrow(try s.importData(original), name)
            XCTAssertEqual(try s.importData(original).schemaVersion,
                           ProgressState.currentSchemaVersion, name)

            // Save → load → equal, twice, so the upgraded file is itself stable.
            try s.save(state)
            guard case let .loaded(back) = s.load() else { XCTFail(name); continue }
            XCTAssertEqual(back, state, name)
            try s.save(back)
            guard case let .loaded(again) = s.load() else { XCTFail(name); continue }
            XCTAssertEqual(again, state, name)

            // Every saved answer still matches the spot its seed generates today.
            var regraded = 0
            func regrade(_ answer: RoundAnswer, concept: String, seed: UInt64, index: Int,
                         level: DrillLevel) throws {
                let input = try JSONDecoder().decode(SavedDrillInput.self, from: answer.input)
                let reveal = try JSONDecoder().decode(SavedDrillReveal.self, from: answer.reveal)
                XCTAssertTrue(SavedDrillScore.matches(concept: try XCTUnwrap(Concept(rawValue: concept)),
                    seed: seed, index: index, level: level, input: input, reveal: reveal), "\(name) \(answer.attemptID)")
                regraded += 1
            }
            if let round = state.activeRound {
                for (i, a) in round.answers.enumerated() {
                    try regrade(a, concept: round.concept, seed: round.seed, index: i + 2,
                                level: round.level(at: i))
                }
            }
            if let session = state.activeNodeSession {
                for (i, g) in session.answers.enumerated() {
                    try regrade(g.answer, concept: g.concept, seed: session.seed, index: i + 2,
                                level: session.level(at: i))
                }
            }
            let expectedRegrades = name == "schema24-break-even-fold" ? 5 : ["schema1-build3", "schema6-pair-retry",
                                    "schema7-pair-follow-up", "schema8-unit-a-reveal", "schema9-unit-b-draft",
                                   "schema10-course-review-correction", "schema11-table-course-drafts",
                                   "schema12-expanded-course", "schema13-elective-drafts",
                                   "schema14-mastery-review-draft", "schema15-spaced-review-draft", "schema16-journey-review-draft",
                                   "schema17-free-play-quest", "schema18-card-ownership-draft", "schema19-quick-game-knockouts",
                                   "schema20-review-history", "schema21-pair-evidence", "schema22-hidden-styles", "schema23-daily-hand",
                                   "schema24-revised-lesson-drafts"].contains(name) ? 0 : 3
            XCTAssertEqual(regraded, expectedRegrades, name)

            // No key the old build wrote is lost when the current build saves it.
            let saved = try JSONSerialization.jsonObject(with: Data(contentsOf: s.url))
            var old = try XCTUnwrap(JSONSerialization.jsonObject(with: original) as? [String: Any])
            old["schemaVersion"] = nil
            // One value may change: a fold in an exact tie that an earlier build graded wrong.
            let credited = name != "schema24-break-even-fold" ? [] : [
                "/activeNodeSession/answers[0]/answer", "/activeReviewSession/answers[1]/answer", "/activeRound/answers[3]",
            ].flatMap { ["\($0)/band", "\($0)/reveal"] }
            let missing = Self.missingPaths(old, in: saved, path: "")
            XCTAssertEqual(missing, credited, "\(name) lost data on save")
        }
    }

    func testFixtureSpecificContentSurvives() throws {
        func loaded(_ name: String) throws -> ProgressState {
            try freshDirectory()
            guard case let .loaded(state) = try store(with: fixture(name)).load() else {
                throw StoreError.notDecodable
            }
            return state
        }
        let schema1 = try loaded("schema1-build3")
        XCTAssertEqual(schema1.record(for: .showdown).total, 2)
        XCTAssertEqual(schema1.answers.count, 5)
        XCTAssertEqual(schema1.nodes["u1-showdown"]?.cleared, true)
        XCTAssertNotNil(schema1.detailedTrackingStartedAt, "tracking starts at the upgrade")

        let b16 = try loaded("schema2-build16")
        XCTAssertNotNil(b16.tableState)
        XCTAssertEqual(b16.recentHands.count, 2)
        XCTAssertTrue(b16.quickPlaySessions.isEmpty)
        XCTAssertNil(b16.nodes["u1-showdown"]?.best)
        XCTAssertEqual(b16.activeNodeSession?.formatVersion, 2)
        XCTAssertEqual(b16.activeReviewSession?.draft?.ordinal, 0)

        let b22 = try loaded("schema2-build22")
        XCTAssertEqual(b22.quickPlaySessions.count, 2)
        XCTAssertEqual(b22.activeQuickPlaySessionID, b22.quickPlaySessions.last?.id)
        XCTAssertEqual(b22.pendingFirstLesson?.step, .comparison1)
        XCTAssertNil(b22.nodes["u1-showdown"]?.best)

        let b30 = try loaded("schema2-build30")
        XCTAssertEqual(b30.nodes["u1-showdown"]?.best, LessonScore(right: 3, questions: 3))
        XCTAssertEqual(b30.nodes["u1-potMath"]?.best, LessonScore(right: 1, questions: 3))
        XCTAssertEqual(b30.quickPlaySessions.count, 2)

        let b37 = try loaded("schema5-build37")
        XCTAssertEqual(b37.activeRound?.formatVersion, 2)
        XCTAssertEqual(b37.activeRound?.level, 3)
        XCTAssertEqual(b37.dailySummaries.filter { $0.key.level == 2 }.count, 1)
        XCTAssertEqual(b37.lastNodeID, "u1-potMath")
        XCTAssertEqual(b37.nodes["u1-showdown.2"]?.cleared, true)

        let b34 = try loaded("schema3-build34")
        XCTAssertEqual(b34.nodes["u1-showdown"]?.best, LessonScore(right: 3, questions: 3))
        XCTAssertEqual(b34.quickPlaySessions.count, 2)
        for state in [schema1, b16, b22, b30, b34] {
            // No file before schema 4 knows the last lesson, so Learn keeps the old mark.
            XCTAssertNil(state.lastNodeID)
            var closed = state
            closed.activeNodeSession = nil
            let old: MarkedLesson? = Curriculum.suggestsBasicsLesson(in: closed) ? .basics
                : Curriculum.suggestedLesson(in: closed).map { .next($0) }
            XCTAssertEqual(Curriculum.markedLesson(in: closed), old)
        }
        for state in [b16, b22, b30, b34] {
            XCTAssertEqual(state.revision, 14)
            XCTAssertEqual(state.lessonTrend, 1)
            XCTAssertEqual(state.basicsLessonCompleted, true)
            XCTAssertFalse(state.dailySummaries.isEmpty)
            XCTAssertEqual(state.recentEvidence.count, 7)
        }
    }

    func testOlderSchemaIsCopiedByteForByteBeforeUpgrade() throws {
        let original = try fixture("schema2-build30")
        let s = try store(with: original)
        guard case let .loaded(state) = s.load() else { return XCTFail("schema 2 must upgrade") }
        XCTAssertEqual(state.schemaVersion, ProgressState.currentSchemaVersion)

        let backups = try files(containing: "schema-2-")
        XCTAssertEqual(backups.count, 1)
        XCTAssertEqual(try Data(contentsOf: XCTUnwrap(backups.first)), original)
        XCTAssertTrue(try XCTUnwrap(backups.first).lastPathComponent.hasPrefix("progress.schema-2-"))

        let header = try JSONSerialization.jsonObject(with: Data(contentsOf: s.url)) as? [String: Any]
        XCTAssertEqual(header?["schemaVersion"] as? Int, ProgressState.currentSchemaVersion)
        guard case let .loaded(reloaded) = s.load() else { return XCTFail("upgraded file must load") }
        XCTAssertEqual(reloaded, state)
        XCTAssertEqual(try files(containing: "schema-").count, 1, "a current file is not copied again")
    }

    /// The upgrade copies the schema-3 file and leaves `lastNodeID` absent.
    func testSchemaThreeIsCopiedByteForByteBeforeUpgrade() throws {
        let original = try fixture("schema3-build34")
        let s = try store(with: original)
        guard case let .loaded(state) = s.load() else { return XCTFail("schema 3 must upgrade") }
        XCTAssertEqual(state.schemaVersion, ProgressState.currentSchemaVersion)
        XCTAssertNil(state.lastNodeID)

        let backups = try files(containing: "schema-3-")
        XCTAssertEqual(backups.count, 1)
        XCTAssertEqual(try Data(contentsOf: XCTUnwrap(backups.first)), original)

        let header = try JSONSerialization.jsonObject(with: Data(contentsOf: s.url)) as? [String: Any]
        XCTAssertEqual(header?["schemaVersion"] as? Int, ProgressState.currentSchemaVersion)
        XCTAssertNil(header?["lastNodeID"])
    }

    func testSchemaFiveUpgradePreservesSnapshotsAndCopiesTheOriginalBytes() throws {
        let original = try fixture("schema5-build37")
        var expected = try JSONDecoder().decode(ProgressState.self, from: original)
        expected.schemaVersion = ProgressState.currentSchemaVersion
        let s = try store(with: original)

        guard case let .loaded(state) = s.load() else { return XCTFail("schema 5 must upgrade") }
        XCTAssertEqual(state, expected)
        XCTAssertNil(state.pairLesson)
        XCTAssertEqual(try s.importData(original), expected)

        let backups = try files(containing: "schema-5-")
        XCTAssertEqual(backups.count, 1)
        XCTAssertEqual(try Data(contentsOf: XCTUnwrap(backups.first)), original)
        let header = try JSONSerialization.jsonObject(with: Data(contentsOf: s.url)) as? [String: Any]
        XCTAssertEqual(header?["schemaVersion"] as? Int, ProgressState.currentSchemaVersion)
        XCTAssertNil(header?["pairLesson"])
        guard case let .loaded(reloaded) = s.load() else { return XCTFail("upgraded file must load") }
        XCTAssertEqual(reloaded, state)
        XCTAssertEqual(try files(containing: "schema-5-"), backups)
    }

    func testSchemaFiveFileWithPairLessonRequiresRecovery() throws {
        var json = try XCTUnwrap(JSONSerialization.jsonObject(
            with: fixture("schema6-pair-retry")) as? [String: Any])
        let pair = try XCTUnwrap(json["pairLesson"])
        json["schemaVersion"] = 5
        for value in [pair, NSNull()] {
            try freshDirectory()
            json["pairLesson"] = value
            let original = try JSONSerialization.data(withJSONObject: json)
            let s = try store(with: original)

            guard case .unreadable = s.load() else { return XCTFail("schema 5 cannot carry pair progress") }
            XCTAssertThrowsError(try s.importData(original)) { error in
                XCTAssertEqual(error as? StoreError, .notDecodable)
            }
            XCTAssertEqual(try Data(contentsOf: s.url), original)
            XCTAssertTrue(try files(containing: "schema-").isEmpty)
        }
    }

    func testInvalidSavedRetryCursorRequiresRecovery() throws {
        var json = try XCTUnwrap(JSONSerialization.jsonObject(
            with: fixture("schema6-pair-retry")) as? [String: Any])
        var pair = try XCTUnwrap(json["pairLesson"] as? [String: Any])
        pair["retryIndex"] = Int.max
        json["pairLesson"] = pair
        let original = try JSONSerialization.data(withJSONObject: json)
        let s = try store(with: original)

        guard case .unreadable = s.load() else { return XCTFail("invalid retry cursor must require recovery") }
        XCTAssertThrowsError(try s.importData(original)) { error in
            XCTAssertEqual(error as? StoreError, .invalidProgress)
        }
        XCTAssertEqual(try Data(contentsOf: s.url), original)
        XCTAssertTrue(try files(containing: "schema-").isEmpty)
    }

    func testStoreRefusesSavingPairLessonUnderSchemaFive() throws {
        let original = try fixture("schema6-pair-retry")
        let s = try store(with: original)
        var state = try s.importData(original)
        state.schemaVersion = 5

        XCTAssertThrowsError(try s.save(state)) { error in
            XCTAssertEqual(error as? StoreError, .invalidProgress)
        }
        XCTAssertEqual(try Data(contentsOf: s.url), original)
    }

    func testSavedSecondRetryResumesItsDraftAndReveal() throws {
        let original = try fixture("schema6-pair-retry")
        let s = try store(with: original)
        guard case let .loaded(state) = s.load() else { return XCTFail("retry draft must load") }
        var migrated = try JSONDecoder().decode(ProgressState.self, from: original)
        migrated.schemaVersion = ProgressState.currentSchemaVersion
        XCTAssertEqual(state, migrated)
        XCTAssertEqual(try s.importData(original), migrated)
        XCTAssertNil(state.pairLessonFollowUp)
        let backups = try files(containing: "schema-6-")
        XCTAssertEqual(backups.count, 1)
        XCTAssertEqual(try Data(contentsOf: XCTUnwrap(backups.first)), original)
        var pair = try XCTUnwrap(state.pairLesson)
        let question = try XCTUnwrap(pair.currentQuestion)
        XCTAssertEqual(question.id, "solo-01")
        XCTAssertEqual(pair.phase, .retry)
        XCTAssertEqual(pair.retryNumber, 2)
        XCTAssertEqual(pair.retryCount, 2)
        XCTAssertEqual(pair.firstRight, 7)
        XCTAssertEqual(pair.retryRight, 0)
        XCTAssertEqual(pair.selection, .opponent)
        XCTAssertFalse(pair.hintVisible)
        XCTAssertFalse(pair.revealed)
        XCTAssertTrue(pair.apply(.submit))

        var expected = state
        expected.pairLesson = pair
        try s.save(expected)
        guard case let .loaded(reloaded) = s.load() else { return XCTFail("retry reveal must load") }
        let reveal = try XCTUnwrap(reloaded.pairLesson)
        XCTAssertEqual(reloaded, expected)
        XCTAssertEqual(reveal.currentQuestion, question)
        XCTAssertEqual(reveal.retryNumber, 2)
        XCTAssertEqual(reveal.firstRight, 7)
        XCTAssertEqual(reveal.retryRight, 1)
        XCTAssertTrue(reveal.revealed)
        XCTAssertEqual(try files(containing: "schema-"), backups)
    }

    func testFinishedSchemaSixLessonUpgradesWithoutSchedulingAFollowUp() throws {
        let original = try fixture("schema6-pair-retry")
        var legacy = try JSONDecoder().decode(ProgressState.self, from: original)
        var lesson = try XCTUnwrap(legacy.pairLesson)
        XCTAssertTrue(lesson.apply(.submit))
        XCTAssertTrue(lesson.apply(.advance))
        XCTAssertEqual(lesson.phase, .finished)
        legacy.pairLesson = lesson

        let s = try store(with: original)
        try s.save(legacy)
        let legacyBytes = try s.exportData()
        guard case let .loaded(migrated) = s.load() else {
            return XCTFail("completed schema 6 pilot must upgrade")
        }
        legacy.schemaVersion = ProgressState.currentSchemaVersion
        XCTAssertEqual(migrated, legacy)
        XCTAssertNil(migrated.pairLessonFollowUp)
        let backups = try files(containing: "schema-6-")
        XCTAssertEqual(backups.count, 1)
        XCTAssertEqual(try Data(contentsOf: XCTUnwrap(backups.first)), legacyBytes)
    }

    func testSchemaSevenMigrationPreservesBothExactFollowUpHands() throws {
        let original = try fixture("schema7-pair-follow-up")
        let s = try store(with: original)
        guard case let .loaded(state) = s.load() else {
            return XCTFail("schema 7 follow-up file must load")
        }
        var expected = try JSONDecoder().decode(ProgressState.self, from: original)
        expected.schemaVersion = ProgressState.currentSchemaVersion
        expected.reviewHistory = [.init(day: nil, source: .pairFollowUp, skill: .pairComparison, firstTry: true, correct: false)]
        let backups = try files(containing: "schema-7-")
        XCTAssertEqual(backups.count, 1)
        XCTAssertEqual(try Data(contentsOf: XCTUnwrap(backups.first)), original)
        XCTAssertNil(state.unitA)
        XCTAssertEqual(state, expected)
        XCTAssertEqual(try s.exportData(), try s.exportData(expected))
        XCTAssertEqual(try s.importData(original), state)
        XCTAssertEqual(state.pairLesson?.phase, .finished)
        XCTAssertEqual(state.pairLesson?.firstRight, 7)
        XCTAssertEqual(state.pairLesson?.assistedSoloCount, 1)

        var followUp = try XCTUnwrap(state.pairLessonFollowUp)
        let fresh = try XCTUnwrap(followUp.attempt(for: .fresh))
        let review = try XCTUnwrap(followUp.attempt(for: .review))
        XCTAssertTrue(fresh.revealed)
        XCTAssertFalse(fresh.finished)
        XCTAssertNotEqual(fresh.selection, fresh.question.winner)
        XCTAssertFalse(review.revealed)
        XCTAssertFalse(review.finished)
        XCTAssertEqual(review.selection, review.question.winner)
        XCTAssertNotEqual(review.question, fresh.question)
        XCTAssertEqual(followUp.reviewDueDay.raw, "2026-11-24")

        XCTAssertTrue(followUp.apply(.submit, to: .review, today: followUp.reviewDueDay))
        var updated = state
        updated.pairLessonFollowUp = followUp
        try s.save(updated)
        guard case let .loaded(restored) = s.load() else {
            return XCTFail("review reveal must survive a save and reload")
        }
        XCTAssertEqual(restored, updated)
        let restoredFollowUp = try XCTUnwrap(restored.pairLessonFollowUp)
        XCTAssertEqual(restoredFollowUp.attempt(for: .fresh), fresh)
        XCTAssertEqual(restoredFollowUp.attempt(for: .review)?.question, review.question)
        XCTAssertEqual(restoredFollowUp.attempt(for: .review)?.selection, review.selection)
        XCTAssertEqual(restoredFollowUp.attempt(for: .review)?.revealed, true)
        XCTAssertEqual(try files(containing: "schema-"), backups)
    }

    func testSchemaTwentyOnePairEvidenceRoundTripsAndOlderFileRejectsNewMeanings() throws {
        let bytes = try fixture("schema21-pair-evidence")
        let s = try store(with: bytes)
        guard case let .loaded(state) = s.load() else { return XCTFail("schema 21 must load") }
        XCTAssertEqual(try s.importData(bytes), state)
        XCTAssertEqual(try s.importData(s.exportData()), state)
        XCTAssertEqual(state.schemaVersion, ProgressState.currentSchemaVersion)
        XCTAssertEqual(try files(containing: "schema-21-").map { try Data(contentsOf: $0) }, [bytes])
        let evidence = LearningEvidence(state: state)
        XCTAssertEqual(evidence.lessonFirstAnswers, .init(right: 14, total: 14))
        XCTAssertEqual(evidence.pairLessonAnswersWithHelp, 2)
        XCTAssertEqual(evidence.pairSoloAnswers, 16)
        XCTAssertEqual(evidence.reviewFirstAnswers, .init(right: 0, total: 1))
        XCTAssertTrue(evidence.includesUndatedReviews)

        var invalid = state
        invalid.schemaVersion = 20
        XCTAssertThrowsError(try s.importData(JSONEncoder().encode(invalid)))
        invalid.priorPairLessonAnswers = nil
        XCTAssertThrowsError(try s.importData(JSONEncoder().encode(invalid)))
        invalid.schemaVersion = 21
        invalid.reviewHistory = [.init(day: nil, source: .courseReview, skill: .d5, firstTry: true, correct: true)]
        XCTAssertThrowsError(try s.importData(JSONEncoder().encode(invalid)))
    }

    func testSchemaSixFileWithFollowUpRequiresRecovery() throws {
        var json = try XCTUnwrap(JSONSerialization.jsonObject(
            with: fixture("schema7-pair-follow-up")) as? [String: Any])
        let followUp = try XCTUnwrap(json["pairLessonFollowUp"])
        json["schemaVersion"] = 6
        for value in [followUp, NSNull()] {
            try freshDirectory()
            json["pairLessonFollowUp"] = value
            try assertRecovery(for: json, error: .notDecodable)
        }
    }

    func testInvalidOrOrphanedFollowUpRequiresRecovery() throws {
        let json = try XCTUnwrap(JSONSerialization.jsonObject(
            with: fixture("schema7-pair-follow-up")) as? [String: Any])
        var orphan = json
        orphan.removeValue(forKey: "pairLesson")
        try assertRecovery(for: orphan, error: .invalidProgress)

        try freshDirectory()
        var corrupted = json
        var followUp = try XCTUnwrap(json["pairLessonFollowUp"] as? [String: Any])
        followUp["contentVersion"] = 2
        corrupted["pairLessonFollowUp"] = followUp
        try assertRecovery(for: corrupted, error: .invalidProgress)
    }

    func testStoreRefusesSavingFollowUpWithoutItsLessonOrUnderSchemaSix() throws {
        let original = try fixture("schema7-pair-follow-up")
        let s = try store(with: original)
        let state = try s.importData(original)

        var invalid = state
        invalid.schemaVersion = 6
        XCTAssertThrowsError(try s.save(invalid)) { error in
            XCTAssertEqual(error as? StoreError, .invalidProgress)
        }
        for lesson in [nil, PairLessonProgress(seed: 1)] {
            invalid = state
            invalid.pairLesson = lesson
            XCTAssertThrowsError(try s.save(invalid)) { error in
                XCTAssertEqual(error as? StoreError, .invalidProgress)
            }
        }
        XCTAssertEqual(try s.exportData(), original)
    }

    func testFollowUpRemainsValidDuringReplay() throws {
        let original = try fixture("schema7-pair-follow-up")
        let s = try store(with: original)
        var state = try s.importData(original)
        let existingFollowUp = state.pairLessonFollowUp
        var lesson = try XCTUnwrap(state.pairLesson)
        XCTAssertTrue(lesson.restart(seed: 1))
        XCTAssertEqual(lesson.phase, .example)
        state.pairLesson = lesson
        try s.save(state)

        guard case .loaded(let restored) = s.load() else {
            return XCTFail("unfinished replay must keep its earlier follow-up")
        }
        XCTAssertEqual(restored, state)
        XCTAssertEqual(restored.pairLessonFollowUp, existingFollowUp)
    }

    func testSchemaEightResumesAUnitARevealAlongsidePairFollowUps() throws {
        let original = try fixture("schema8-unit-a-reveal")
        let s = try store(with: original)
        guard case let .loaded(state) = s.load() else {
            return XCTFail("schema 8 Unit A reveal must load")
        }
        let backup = try XCTUnwrap(files(containing: "schema-8-").first)
        XCTAssertEqual(try Data(contentsOf: backup), original)
        XCTAssertEqual(try s.importData(original), state)
        XCTAssertNil(state.unitB)
        let legacy = try s.importData(fixture("schema7-pair-follow-up"))
        var unit = try XCTUnwrap(state.unitA)
        var expected = legacy
        expected.unitA = unit
        expected.unitACardDraft = CardOwnershipDraft(legacyChoiceActivityID: "A1-01")
        XCTAssertEqual(state, expected)
        XCTAssertTrue(unit.isValid)
        XCTAssertEqual(unit.lesson, .privateCards)
        XCTAssertEqual(unit.activity?.id, "A1-01")
        XCTAssertEqual(unit.selection, 1)
        XCTAssertTrue(unit.revealed)
        XCTAssertEqual(unit.answeredCorrectly, false)
        XCTAssertFalse(unit.apply(.submit), "A revealed answer cannot be submitted twice.")
        XCTAssertTrue(unit.apply(.advance))

        expected.unitA = unit
        expected.unitACardDraft = nil
        try s.save(expected)
        guard case let .loaded(restored) = s.load() else {
            return XCTFail("Unit A must resume at the next activity")
        }
        XCTAssertEqual(restored, expected)
        XCTAssertNotEqual(restored.unitA?.activity?.id, state.unitA?.activity?.id)
        XCTAssertEqual(try files(containing: "schema-"), [backup])
    }

    func testSchemaNineKeepsTheUnitBBestFiveDraftAndEarlierProgress() throws {
        let original = try fixture("schema9-unit-b-draft")
        let s = try store(with: original)
        guard case let .loaded(state) = s.load() else { return XCTFail("schema 9 must load") }
        let backup = try XCTUnwrap(files(containing: "schema-9-").first)
        XCTAssertEqual(try Data(contentsOf: backup), original)
        var expected = try s.importData(fixture("schema8-unit-a-reveal"))
        let unit = try XCTUnwrap(state.unitB)
        expected.unitB = unit
        XCTAssertEqual(state, expected)
        XCTAssertEqual(unit.lesson, .bestFive)
        XCTAssertEqual(unit.selectedCardIndices, [0, 2])
        XCTAssertFalse(unit.canSubmit)
        XCTAssertFalse(unit.revealed)
        XCTAssertEqual(unit.pairBestFirstRight, expected.pairLesson?.bestFirstRight)
    }

    func testSchemaTenRestoresAReviewCorrectionWithoutReplacingCourseDrafts() throws {
        let original = try fixture("schema10-course-review-correction")
        let s = try store(with: original)
        guard case let .loaded(state) = s.load() else { return XCTFail("schema 10 must load") }
        let backup = try XCTUnwrap(files(containing: "schema-10-").first)
        XCTAssertEqual(try Data(contentsOf: backup), original)
        XCTAssertNil(state.tableCourse)
        var expected = try s.importData(fixture("schema9-unit-b-draft"))
        let review = try XCTUnwrap(state.courseReview)
        XCTAssertEqual(review.scope, .all)
        XCTAssertEqual(review.phase, .retry)
        XCTAssertTrue(review.revealed)
        XCTAssertEqual(review.coveredCount, 5)
        XCTAssertEqual(review.retryCount, 1)
        XCTAssertEqual(review.setCount, 2)
        expected.courseReview = review
        expected.reviewOpenAtUpgrade = 104
        XCTAssertEqual(state, expected)
    }

    func testSchemaElevenRestoresSeparateTableDraftsAndEarlierReview() throws {
        let original = try fixture("schema11-table-course-drafts")
        let s = try store(with: original)
        guard case let .loaded(state) = s.load() else { return XCTFail("schema 11 must load") }
        let backup = try XCTUnwrap(files(containing: "schema-11-").first)
        XCTAssertEqual(try Data(contentsOf: backup), original)
        let earlier = try s.importData(fixture("schema10-course-review-correction"))
        XCTAssertEqual(state.courseReview, earlier.courseReview)
        for (unit, lesson) in [(TableCourseUnit.turns, TableCourseLesson.c1), (.chips, .d1), (.startingHands, .e1)] {
            let progress = try XCTUnwrap(state.progress(in: unit))
            XCTAssertEqual(progress.lesson, lesson)
            XCTAssertEqual(progress.selection, 0)
            XCTAssertTrue(progress.canSubmit)
            XCTAssertFalse(progress.revealed)
        }
    }

    func testSchemaTwelveRoundTripsNewCourseAndRetainsEarlierDrafts() throws {
        let bytes = try fixture("schema12-expanded-course")
        let s = try store(with: bytes)
        guard case let .loaded(state) = s.load() else { return XCTFail("schema 12 must load") }
        let backup = try XCTUnwrap(files(containing: "schema-12-").first)
        XCTAssertEqual(try Data(contentsOf: backup), bytes)
        XCTAssertNil(state.progress(in: .expectedValue))
        XCTAssertNil(state.progress(in: .boardPatterns))
        let earlier = try s.importData(fixture("schema11-table-course-drafts"))
        XCTAssertEqual(state.courseReview, earlier.courseReview)
        for unit in [TableCourseUnit.turns, .chips, .startingHands] {
            XCTAssertEqual(state.progress(in: unit), earlier.progress(in: unit))
        }
        XCTAssertEqual(state.progress(in: .capstone)?.lesson, .i1)
        XCTAssertEqual(state.progress(in: .capstone)?.selection, 0)
        XCTAssertEqual(state.progress(in: .capstone)?.canSubmit, true)
        XCTAssertEqual(state.progress(in: .combinations)?.lesson, .j1)
        XCTAssertEqual(state.progress(in: .combinations)?.selection, 1)
        XCTAssertEqual(state.progress(in: .combinations)?.revealed, true)
    }

    func testSchemaThirteenUpgradeRetainsPriorDraftsAndEachElectiveState() throws {
        let bytes = try fixture("schema13-elective-drafts")
        let s = try store(with: bytes)
        guard case let .loaded(state) = s.load() else { return XCTFail("schema 13 must load") }
        let backup = try XCTUnwrap(files(containing: "schema-13-").first)
        XCTAssertEqual(try Data(contentsOf: backup), bytes)
        XCTAssertEqual(state.schemaVersion, ProgressState.currentSchemaVersion)
        XCTAssertNil(state.progress(in: .allIns))
        XCTAssertNil(state.progress(in: .tableContexts))
        XCTAssertNil(state.progress(in: .independentHands))
        let older = try s.importData(fixture("schema12-expanded-course"))
        var withoutNewElectives = state
        withoutNewElectives.tableCourse?.removeValue(forKey: TableCourseUnit.expectedValue.rawValue)
        withoutNewElectives.tableCourse?.removeValue(forKey: TableCourseUnit.boardPatterns.rawValue)
        XCTAssertEqual(withoutNewElectives, older)
        let ev = try XCTUnwrap(state.progress(in: .expectedValue))
        XCTAssertEqual(ev.lesson, .k1)
        XCTAssertEqual(ev.selection, 0)
        XCTAssertTrue(ev.canSubmit)
        XCTAssertFalse(ev.revealed)
        let boards = try XCTUnwrap(state.progress(in: .boardPatterns))
        XCTAssertEqual(boards.lesson, .l1)
        XCTAssertEqual(boards.selection, 1)
        XCTAssertTrue(boards.revealed)
    }

    func testSchemaFourteenRestoresMixedCorrectionAndIndependentReveal() throws {
        let bytes = try fixture("schema14-mastery-review-draft")
        let s = try store(with: bytes)
        guard case let .loaded(state) = s.load() else { return XCTFail("schema 14 must load") }
        let backup = try XCTUnwrap(files(containing: "schema-14-").first)
        XCTAssertEqual(try Data(contentsOf: backup), bytes)
        XCTAssertEqual(state.schemaVersion, ProgressState.currentSchemaVersion)
        XCTAssertEqual(state.masteryReview?.keys.sorted(), ["d7", "d8"])
        XCTAssertTrue(state.masteryReviewDue(on: DayKey(Date())).isEmpty)
        XCTAssertEqual(state.progress(in: .allIns)?.phase, .finished)
        let lesson = try XCTUnwrap(state.progress(in: .independentHands))
        XCTAssertEqual(lesson.contentVersion, 1)
        XCTAssertEqual(lesson.activity?.id, "N1-01")
        XCTAssertEqual(lesson.activity?.choices(in: .english),
                       ["Calling has higher EV", "Folding has higher EV", "They are equal"])
        XCTAssertTrue(lesson.revealed)
        XCTAssertEqual(lesson.answeredCorrectly, false)
        let review = try XCTUnwrap(state.courseReview)
        XCTAssertEqual(review.scope, .tableUnit(.allIns))
        XCTAssertEqual(review.phase, .retry)
        XCTAssertFalse(review.revealed)
        XCTAssertTrue(review.canSubmit)
        XCTAssertEqual(review.activity?.id, "D8-review-03")
        XCTAssertEqual(review.firstRight, 1)
        XCTAssertEqual(review.retryCount, 1)
        var resumed = review
        XCTAssertTrue(resumed.apply(.submit))
        XCTAssertTrue(resumed.apply(.advance))
        XCTAssertEqual(resumed.retryRight, 1)
        XCTAssertEqual(resumed.firstRight, 1)

        var old = try XCTUnwrap(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
        old["schemaVersion"] = 13
        try freshDirectory()
        try assertRecovery(for: old, error: .invalidProgress)
    }

    func testVersionOneFinalQuestionRemainsScoredAfterSchemaFourteenUpgrade() throws {
        let fixtureBytes = try fixture("schema14-mastery-review-draft")
        var original = try XCTUnwrap(JSONSerialization.jsonObject(with: fixtureBytes) as? [String: Any])
        var table = try XCTUnwrap(original["tableCourse"] as? [String: Any])
        var draft = try XCTUnwrap(table["independentHands"] as? [String: Any])
        draft["lesson"] = "n3"
        draft["activityIndex"] = 5
        draft["firstAnswers"] = [1, 0, 0, 0]
        draft["selection"] = 0
        draft["priorResults"] = ["n1", "n2"].map {
            ["lesson": $0, "firstRight": 5, "questionCount": 5, "retryRight": 0, "retryCount": 0]
        }
        table["independentHands"] = draft
        original["tableCourse"] = table
        let bytes = try JSONSerialization.data(withJSONObject: original)
        let s = try store(with: bytes)
        guard case let .loaded(state) = s.load() else { return XCTFail("schema 14 must load") }
        var progress = try XCTUnwrap(state.progress(in: .independentHands))
        XCTAssertEqual(progress.contentVersion, 1)
        XCTAssertEqual(progress.activity?.id, "N3-05")
        XCTAssertEqual(progress.selection, 0)
        XCTAssertFalse(progress.revealed)
        XCTAssertTrue(progress.apply(.submit))
        XCTAssertEqual(progress.answeredCorrectly, true)
        XCTAssertTrue(progress.apply(.advance))
        XCTAssertEqual(progress.completedResults.last?.firstRight, 5)
        XCTAssertEqual(progress.completedResults.last?.questionCount, 5)
        XCTAssertEqual(try files(containing: "schema-14-").map { try Data(contentsOf: $0) }, [bytes])
    }

    func testSchemaFifteenRestoresExactSpacedRetryAndRejectsDowngrade() throws {
        let bytes = try fixture("schema15-spaced-review-draft")
        let s = try store(with: bytes)
        guard case let .loaded(state) = s.load() else { return XCTFail("schema 15 must load") }
        let original = try XCTUnwrap(files(containing: "schema-15-").first)
        XCTAssertEqual(try Data(contentsOf: original), bytes)
        XCTAssertEqual(state.schemaVersion, ProgressState.currentSchemaVersion)
        XCTAssertNil(state.progress(in: .readHands))
        XCTAssertNil(state.progress(in: .decideHands))
        XCTAssertEqual(state.progress(in: .allIns)?.contentVersion, 2)
        XCTAssertEqual(state.masteryReview?.keys.sorted(), ["d7", "d8"])
        let review = try XCTUnwrap(state.courseReview)
        XCTAssertEqual(review.scope, .spacedMastery)
        XCTAssertEqual(review.phase, .retry)
        XCTAssertEqual(review.activity?.id, "D8-spaced-01")
        XCTAssertEqual(review.firstRight, 1)
        XCTAssertTrue(review.canSubmit)

        var old = try XCTUnwrap(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
        old["schemaVersion"] = 14
        try freshDirectory()
        try assertRecovery(for: old, error: .invalidProgress)
    }

    func testSchemaSixteenRestoresMissedTopicAndMixedReviewDraft() throws {
        let bytes = try fixture("schema16-journey-review-draft")
        let s = try store(with: bytes)
        guard case let .loaded(state) = s.load() else { return XCTFail("schema 16 must load") }
        var expected = try JSONDecoder().decode(ProgressState.self, from: bytes)
        expected.schemaVersion = ProgressState.currentSchemaVersion
        expected.reviewOpenAtUpgrade = 5
        XCTAssertEqual(state, expected)
        XCTAssertEqual(try files(containing: "schema-16-").map { try Data(contentsOf: $0) }, [bytes])
        XCTAssertNil(state.freePlayQuest)
        let path = try XCTUnwrap(state.progress(in: .readHands))
        XCTAssertEqual(path.lesson, .r2)
        XCTAssertEqual(path.completedResults.first?.firstRight, 5)
        XCTAssertEqual(path.completedResults.first?.retryRight, 1)
        XCTAssertEqual(path.completedResults.first?.missedJourneySkills, [.journeyRange])
        let review = try XCTUnwrap(state.courseReview)
        XCTAssertEqual(review.scope, .journeyPractice)
        XCTAssertEqual(review.selection, 1)
        XCTAssertTrue(review.activity?.id.hasPrefix("JR-range-") == true)
        XCTAssertTrue(review.canSubmit)

        var old = try XCTUnwrap(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
        old["schemaVersion"] = 15
        try freshDirectory()
        try assertRecovery(for: old, error: .invalidProgress)
    }

    func testSchemaSeventeenRestoresQuestWithUnrelatedDraftsAndAppointments() throws {
        let bytes = try fixture("schema17-free-play-quest")
        let s = try store(with: bytes)
        guard case let .loaded(state) = s.load() else { return XCTFail("schema 17 must load") }
        XCTAssertEqual(state.schemaVersion, ProgressState.currentSchemaVersion)
        XCTAssertEqual(try Data(contentsOf: XCTUnwrap(try files(containing: "schema-17-").first)), bytes)
        XCTAssertEqual(state.freePlayQuest?.correct, 1)
        XCTAssertEqual(state.freePlayQuest?.response?.handID, state.tableState?.handID)
        XCTAssertEqual(state.freePlayQuest?.response?.category, 1)
        let previous = try JSONDecoder().decode(ProgressState.self, from: fixture("schema16-journey-review-draft"))
        XCTAssertEqual(state.progress(in: .readHands), previous.progress(in: .readHands))
        XCTAssertEqual(state.courseReview, previous.courseReview)
        XCTAssertEqual(state.masteryReview?.keys.sorted(), ["d7", "d8"])

        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
        json["schemaVersion"] = 16
        try freshDirectory()
        try assertRecovery(for: json, error: .notDecodable)

        json["schemaVersion"] = 17
        json.removeValue(forKey: "tableState")
        try freshDirectory()
        try assertRecovery(for: json, error: .invalidProgress)
    }

    func testNewElectivesCannotAppearInAnOlderStoreVersion() throws {
        let bytes = try fixture("schema13-elective-drafts")
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
        json["schemaVersion"] = 12
        try assertRecovery(for: json, error: .invalidProgress)
    }

    func testUpgradeKeepsASelectedOwnershipChoiceThroughItsReveal() throws {
        let latest = try fixture("schema18-card-ownership-draft")
        var old = try XCTUnwrap(JSONSerialization.jsonObject(with: latest) as? [String: Any])
        var unitJSON = try XCTUnwrap(old["unitA"] as? [String: Any])
        unitJSON["selection"] = 1
        old["unitA"] = unitJSON
        old["schemaVersion"] = 17
        old.removeValue(forKey: "unitACardDraft")
        let bytes = try JSONSerialization.data(withJSONObject: old)
        let s = try store(with: bytes)
        guard case var .loaded(state) = s.load() else { return XCTFail("The old choice must load") }

        var unit = try XCTUnwrap(state.unitA)
        XCTAssertEqual(unit.selection, 1)
        XCTAssertEqual(unit.activity?.title(in: .english), "Which cards are private?")
        XCTAssertEqual(state.unitACardDraft?.usesMultipleChoice, true)
        XCTAssertEqual(try Data(contentsOf: XCTUnwrap(try files(containing: "schema-17-").first)), bytes)

        XCTAssertTrue(unit.apply(.submit))
        XCTAssertEqual(unit.answeredCorrectly, false)
        state.unitA = unit
        let reopened = try s.importData(s.exportData(state))
        XCTAssertEqual(reopened.unitA?.selection, 1)
        XCTAssertEqual(reopened.unitA?.revealed, true)
        XCTAssertEqual(reopened.unitACardDraft?.usesMultipleChoice, true)
    }

    func testCheckedOwnershipRestoresTheWrongCardAndKeepsTheRightOne() throws {
        let s = try store(with: fixture("schema18-card-ownership-draft"))
        guard case var .loaded(state) = s.load() else { return XCTFail("Card pick must load") }
        var unit = try XCTUnwrap(state.unitA)
        let activity = try XCTUnwrap(unit.activity)
        let pick = try XCTUnwrap(activity.pick)
        let right = try XCTUnwrap(pick.mine.first { $0.description == "Qh" })
        let wrong = try XCTUnwrap(pick.shared.first { $0.description == "2s" })
        state.unitACardDraft = CardOwnershipDraft(activityID: activity.id, picked: [right, wrong])
        XCTAssertTrue(unit.apply(.select(1)))
        XCTAssertTrue(unit.apply(.submit))
        state.unitA = unit
        let reopened = try s.importData(s.exportData(state))

        var attempt = CardOwnershipAttempt(pick: pick, restoring: reopened.unitA?.answeredCorrectly,
                                            draft: reopened.unitACardDraft)
        XCTAssertEqual(attempt.picked, [right, wrong])
        XCTAssertEqual(attempt.phase, .wrong([wrong]))
        attempt.tryAgain()
        XCTAssertEqual(attempt.picked, [right])
        state.unitACardDraft = CardOwnershipDraft(activityID: activity.id, correction: attempt)
        let reopenedCorrection = try s.importData(s.exportData(state))
        attempt = CardOwnershipAttempt(pick: pick, restoring: reopenedCorrection.unitA?.answeredCorrectly,
                                       draft: reopenedCorrection.unitACardDraft)
        XCTAssertEqual(attempt.phase, .picking)
        XCTAssertEqual(attempt.picked, [right])

        let remaining = try XCTUnwrap(pick.answer.first { $0 != right })
        XCTAssertTrue(attempt.toggle(remaining))
        XCTAssertEqual(attempt.check(), true)
        state.unitACardDraft = CardOwnershipDraft(activityID: activity.id, correction: attempt)
        let reopenedSuccess = try s.importData(s.exportData(state))
        XCTAssertEqual(reopenedSuccess.unitA?.answeredCorrectly, false)
        XCTAssertEqual(CardOwnershipAttempt(pick: pick, restoring: false, draft: reopenedSuccess.unitACardDraft).phase,
                       .correct)
    }

    func testSchemaEighteenRestoresAnUnconfirmedCardPick() throws {
        let bytes = try fixture("schema18-card-ownership-draft")
        let s = try store(with: bytes)
        guard case let .loaded(state) = s.load() else { return XCTFail("schema 18 must load") }
        let activity = try XCTUnwrap(state.unitA?.activity)
        let pick = try XCTUnwrap(activity.pick)
        let attempt = CardOwnershipAttempt(pick: pick, restoring: nil, draft: state.unitACardDraft)
        XCTAssertEqual(attempt.picked.map(\.description), ["Qh"])
        XCTAssertFalse(attempt.canCheck)
        XCTAssertNil(state.unitA?.answeredCorrectly)
        XCTAssertEqual(try s.importData(try s.exportData(state)), state)

        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
        json["schemaVersion"] = 17
        try freshDirectory()
        try assertRecovery(for: json, error: .notDecodable)
    }

    func testExpandedUnitsRequireSchemaTwelve() throws {
        let bytes = try fixture("schema12-expanded-course")
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
        json["schemaVersion"] = 11
        try assertRecovery(for: json, error: .invalidProgress)
    }

    func testTableCourseRejectsOlderSchemaAndMismatchedUnitOrOrphanedMilestone() throws {
        let original = try XCTUnwrap(JSONSerialization.jsonObject(
            with: fixture("schema11-table-course-drafts")) as? [String: Any])
        var downgraded = original
        downgraded["schemaVersion"] = 10
        try assertRecovery(for: downgraded, error: .notDecodable)

        try freshDirectory()
        downgraded["tableCourse"] = NSNull()
        try assertRecovery(for: downgraded, error: .notDecodable)

        try freshDirectory()
        var invalid = original
        let drafts = try XCTUnwrap(original["tableCourse"] as? [String: Any])
        invalid["tableCourse"] = ["chips": try XCTUnwrap(drafts["turns"])]
        try assertRecovery(for: invalid, error: .invalidProgress)

        try freshDirectory()
        let milestone = TableCourseProgress(unit: .milestone)
        invalid["tableCourse"] = ["milestone": try JSONSerialization.jsonObject(with: JSONEncoder().encode(milestone))]
        try assertRecovery(for: invalid, error: .invalidProgress)
    }

    func testCourseReviewRequiresSchemaTenAndStudiedSkills() throws {
        let original = try XCTUnwrap(JSONSerialization.jsonObject(
            with: fixture("schema10-course-review-correction")) as? [String: Any])
        var downgraded = original
        downgraded["schemaVersion"] = 9
        try assertRecovery(for: downgraded, error: .notDecodable)

        try freshDirectory()
        downgraded["courseReview"] = NSNull()
        try assertRecovery(for: downgraded, error: .notDecodable)

        try freshDirectory()
        var unsupported = original
        unsupported.removeValue(forKey: "unitB")
        try assertRecovery(for: unsupported, error: .invalidProgress)
    }

    func testUnitBRequiresSchemaNineAndVerifiedPairResult() throws {
        let original = try XCTUnwrap(JSONSerialization.jsonObject(
            with: fixture("schema9-unit-b-draft")) as? [String: Any])
        var mismatched = original
        mismatched["schemaVersion"] = 8
        try assertRecovery(for: mismatched, error: .notDecodable)

        try freshDirectory()
        mismatched["unitB"] = NSNull()
        try assertRecovery(for: mismatched, error: .notDecodable)

        try freshDirectory()
        var orphan = original
        orphan.removeValue(forKey: "pairLesson")
        orphan.removeValue(forKey: "pairLessonFollowUp")
        try assertRecovery(for: orphan, error: .invalidProgress)

        try freshDirectory()
        var unsupportedScore = original
        var unit = try XCTUnwrap(original["unitB"] as? [String: Any])
        var results = try XCTUnwrap(unit["priorResults"] as? [[String: Any]])
        let pairResult = try XCTUnwrap(results.firstIndex { $0["lesson"] as? String == "b2" })
        XCTAssertEqual(results[pairResult]["firstRight"] as? Int, 7)
        results[pairResult]["firstRight"] = 8
        unit["priorResults"] = results
        unsupportedScore["unitB"] = unit
        try assertRecovery(for: unsupportedScore, error: .invalidProgress)
    }

    func testOlderFileWithUnitARequiresRecovery() throws {
        var json = try XCTUnwrap(JSONSerialization.jsonObject(
            with: fixture("schema8-unit-a-reveal")) as? [String: Any])
        let unit = try XCTUnwrap(json["unitA"])
        json["schemaVersion"] = 7
        for value in [unit, NSNull()] {
            try freshDirectory()
            json["unitA"] = value
            try assertRecovery(for: json, error: .notDecodable)
        }
    }

    func testMalformedUnitARequiresRecovery() throws {
        var json = try XCTUnwrap(JSONSerialization.jsonObject(
            with: fixture("schema8-unit-a-reveal")) as? [String: Any])
        json["unitA"] = true
        try assertRecovery(for: json, error: .notDecodable)
    }

    func testInvalidUnitAContentVersionRequiresRecovery() throws {
        var json = try XCTUnwrap(JSONSerialization.jsonObject(
            with: fixture("schema8-unit-a-reveal")) as? [String: Any])
        var unit = try XCTUnwrap(json["unitA"] as? [String: Any])
        unit["contentVersion"] = 2
        json["unitA"] = unit
        try assertRecovery(for: json, error: .invalidProgress)
    }

    func testStoreRefusesSavingUnitAUnderSchemaSeven() throws {
        let original = try fixture("schema7-pair-follow-up")
        let s = try store(with: original)
        var invalid = try s.importData(fixture("schema8-unit-a-reveal"))
        invalid.schemaVersion = 7
        XCTAssertThrowsError(try s.save(invalid)) { error in
            XCTAssertEqual(error as? StoreError, .invalidProgress)
        }
        XCTAssertEqual(try s.exportData(), original)
    }

    private func assertRecovery(for json: [String: Any], error expected: StoreError) throws {
        let original = try JSONSerialization.data(withJSONObject: json)
        let s = try store(with: original)

        guard case .unreadable = s.load() else { return XCTFail("invalid save must require recovery") }
        XCTAssertThrowsError(try s.importData(original)) { error in
            XCTAssertEqual(error as? StoreError, expected)
        }
        XCTAssertEqual(try s.exportData(), original)
        XCTAssertTrue(try files(containing: "schema-").isEmpty)
    }

    func testSchemaOneBackupKeepsItsVersionInTheName() throws {
        let original = try fixture("schema1-build3")
        let s = try store(with: original)
        guard case .loaded = s.load() else { return XCTFail("schema 1 must upgrade") }
        let backups = try files(containing: "schema-1-")
        XCTAssertEqual(backups.count, 1)
        XCTAssertEqual(try Data(contentsOf: XCTUnwrap(backups.first)), original)
    }

    func testFailedBackupCopyAbortsUpgradeAndLeavesOriginalUntouched() throws {
        let original = try fixture("schema2-build22")
        let s = try store(with: original)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: dir.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: dir.path) }

        guard case .unreadable = s.load() else { return XCTFail("a failed copy must surface") }
        XCTAssertEqual(try Data(contentsOf: s.url), original)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: dir.path), ["progress.json"])
    }

    func testNewerSchemaIsRefusedAsUnsupported() throws {
        var json = try XCTUnwrap(JSONSerialization.jsonObject(
            with: fixture("schema2-build30")) as? [String: Any])
        let current = ProgressState.currentSchemaVersion
        json["schemaVersion"] = current + 1
        let future = try JSONSerialization.data(withJSONObject: json)
        let s = try store(with: future)

        guard case .unreadable = s.load() else { return XCTFail("future schema must require recovery") }
        XCTAssertEqual(try Data(contentsOf: s.url), future)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: dir.path), ["progress.json"])
        XCTAssertThrowsError(try s.importData(future)) { error in
            XCTAssertEqual(error as? StoreError, .unsupportedSchemaVersion(found: current + 1, supported: current))
        }
    }

    /// Why every new key must bump the schema: a build reads an unknown key at its own
    /// schema version without complaint, then drops it on the next save. Bumping the
    /// version turns that silent loss into a refused file and the recovery screen.
    func testUnknownKeyAtTheCurrentSchemaIsDroppedOnSave() throws {
        let s = ProgressionStore(url: dir.appendingPathComponent("progress.json"))
        var state = ProgressState()
        state.updateRecord(for: .outs) { $0.total = 3; $0.correct = 2 }
        try s.save(state)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(
            with: Data(contentsOf: s.url)) as? [String: Any])
        json["futureField"] = ["kept": true]
        try JSONSerialization.data(withJSONObject: json).write(to: s.url)

        guard case let .loaded(read) = s.load() else { return XCTFail("unknown keys are tolerated") }
        try s.save(read)
        let saved = try XCTUnwrap(JSONSerialization.jsonObject(
            with: Data(contentsOf: s.url)) as? [String: Any])
        XCTAssertNil(saved["futureField"], "the downgrade gap: the key is gone after one save")
        XCTAssertEqual(Self.missingPaths(json, in: saved, path: ""), ["/futureField"])
        XCTAssertEqual(try files(containing: "schema-").count, 0)
    }

    /// Paths present in `old` whose value is absent or different in `new`. Arrays of
    /// strings compare as sets, because `Set<String>` encodes in no fixed order.
    static func missingPaths(_ old: Any, in new: Any, path: String) -> [String] {
        switch old {
        case let dict as [String: Any]:
            guard let other = new as? [String: Any] else { return [path] }
            return dict.keys.sorted().flatMap { key -> [String] in
                guard let value = other[key] else { return ["\(path)/\(key)"] }
                return missingPaths(dict[key]!, in: value, path: "\(path)/\(key)")
            }
        case let strings as [String]:
            guard let other = new as? [String], Set(strings) == Set(other),
                  strings.count == other.count else { return [path] }
            return []
        case let array as [Any]:
            guard let other = new as? [Any], other.count == array.count else { return [path] }
            return array.indices.flatMap { missingPaths(array[$0], in: other[$0], path: "\(path)[\($0)]") }
        default:
            return (old as? NSObject)?.isEqual(new) == true ? [] : [path]
        }
    }
}
