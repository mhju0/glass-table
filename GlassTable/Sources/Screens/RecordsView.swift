// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import SwiftUI
import UIKit
import GlassTableDrills

/// The 기술 segment of Records (also pushed alone, from older entry points): practice counts, the week, skill
/// stages and table habits.
struct RecordsView: View {
    @Environment(ProgressionModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.learningLanguage) private var language
    @Environment(\.scenePhase) private var scenePhase
    @State private var clockRefresh = 0
    @State private var detailsExpanded = false
    var onContinue: () -> Void = {}
    var onOpenReview: () -> Void = {}
    /// Inside the 기록 screen's 기술 segment: no title, scroll view or back button of its own.
    var embedded = false
    @State private var replay: Concept?
    @State private var replaySeed: UInt64 = 0
    @State private var selectedPracticeConcept: Concept?

    /// Only concepts the user has actually met. An untouched roster reads as a
    /// to-do list, which is the path's job, not this screen's.
    private var studied: [Concept] {
        Concept.allCases.filter { model.record(for: $0).total > 0 }
    }

    var body: some View {
        Group {
            if embedded {
                content
            } else {
                ScrollView { content }
                    .gtTabBarClearance()
                    .background(FeltBackground())
                    .gtChrome(leading: {
                        ChromeButton.back(language.text("기록으로", "Back to Records")) { dismiss() }
                            .accessibilityIdentifier("activity-back")
                    })
            }
        }
