// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import SwiftUI
import UniformTypeIdentifiers
import GlassTableDrills

struct SettingsView: View {
    @Environment(\.learningLanguage) private var language
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(ProgressionModel.self) private var model
    @AppStorage(AppAppearance.storageKey) private var appearance = AppAppearance.system
    @Environment(LanguageSettings.self) private var languageSettings
    @AppStorage(AppFeedback.soundKey) private var soundOn = false
    @AppStorage(AppFeedback.hapticsKey) private var hapticsOn = true
    @State private var showGlossary = false
    @State private var showBackup = false
    @State private var showTableLook = false
    @AppStorage(TableFelt.storageKey) private var feltChoice = TableFelt.green.rawValue
    @AccessibilityFocusState(for: .voiceOver) private var glossaryButtonFocused: Bool
    @State private var showGuide = false
    @State private var showFirstLesson = false
    @State private var showLicense = false
    @State private var showResponsible = false
    @State private var showRatingInfo = false
    private let isKorea = KoreanRating.isKorea()
    @State private var reminder = DailyReminder.shared
    @AppStorage(DailyReminder.minutesKey) private var reminderMinutes = DailyReminder.defaultMinutes
    private static let privacyURL =
        URL(string: "https://mhju0.github.io/glass-table/privacy-policy.html")!
    static func feedbackURL(in language: LearningLanguage) -> URL {
        URL(string: "mailto:mj.apps.support@gmail.com?subject="
            + language.text("Glass%20Table%20%ED%94%BC%EB%93%9C%EB%B0%B1", "Glass%20Table%20feedback"))!
    }
    private func preferenceRow(_ title: String, _ value: String) -> some View {
        let name = Text(title).font(GT.semibold(15))
        let selection = Text(value).foregroundStyle(GT.inkSecondary)
        let chevron = Image(systemName: "chevron.up.chevron.down")
            .font(.system(size: 12, weight: .semibold))
            .accessibilityHidden(true)
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: GT.Space.related) {
                name.fixedSize()
                Spacer(minLength: GT.Space.compact)
                selection.fixedSize()
                chevron
            }
            HStack(spacing: GT.Space.related) {
                VStack(alignment: .leading, spacing: 3) {
                    name
                    selection
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                chevron
            }
        }
        .frame(maxWidth: .infinity, minHeight: 44)
        .multilineTextAlignment(.leading)
        .contentShape(Rectangle())
    }

    private var tableLookRow: some View {
        // Keep both labels in the accessibility tree when the row stacks.
        let stacked = dynamicTypeSize.isAccessibilitySize
        let layout = stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 3))
            : AnyLayout(HStackLayout(spacing: GT.Space.related))
        return HStack(spacing: GT.Space.related) {
            layout {
                Text(language.text("테이블 꾸미기", "Table look"))
                    .font(GT.semibold(15))
                if !stacked { Spacer(minLength: GT.Space.compact) }
                Text(TableFelt.resolved(feltChoice, in: model.state).title(in: language))
                    .font(GT.body(15))
                    .foregroundStyle(GT.inkSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, minHeight: 44)
        .multilineTextAlignment(.leading)
        .contentShape(Rectangle())
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title).font(GT.semibold(13)).tracking(0.3).foregroundStyle(GT.onFeltMuted)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
            .padding(.top, GT.Space.related)
    }

    private var version: String {
        let short = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        return "\(short) (\(build))"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(language.text("설정", "Settings")).font(GT.title(30)).foregroundStyle(GT.onFelt)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.top, GT.Space.edge)
                sectionHeader(language.text("언어와 화면", "Language and display"))
                VStack(spacing: 0) {
                    Menu {
                        ForEach(AppLanguage.allCases) { option in
                            Button {
                                languageSettings.preference = option
                            } label: {
                                Label(option == .system ? language.text("기기 설정", "System") : option.title,
                                      systemImage: languageSettings.preference == option ? "checkmark" : "")
                            }.accessibilityIdentifier("language-\(option.rawValue)")
                        }
                    } label: {
                        preferenceRow(language.text("언어", "Language"),
                                      languageSettings.preference == .system ? language.text("기기 설정", "System") : languageSettings.preference.title)
                    }.accessibilityIdentifier("settings-language")
                    Divider()
                    Menu {
                        ForEach(AppAppearance.allCases) { mode in
                            Button { appearance = mode } label: {
                                Label(mode.title(in: language), systemImage: appearance == mode ? "checkmark" : "")
                            }.accessibilityIdentifier("appearance-\(mode.rawValue)")
                        }
                    } label: {
                        preferenceRow(language.text("화면 모드", "Appearance"), appearance.title(in: language))
                    }.accessibilityIdentifier("settings-appearance")
                    Divider()
                    Button { showTableLook = true } label: {
                        tableLookRow
                    }
                    .buttonStyle(GTPress())
                    .accessibilityIdentifier("settings-table-look")
                }
                .font(GT.body(15)).foregroundStyle(GT.ink).tint(GT.ink)
                .gtInset(GT.Space.card).gtCard()
                sectionHeader(language.text("소리·진동·알림", "Sound, haptics and reminder"))
                VStack(alignment: .leading, spacing: 0) {
                    Toggle(language.text("효과음", "Sound"), isOn: $soundOn)
                        .font(GT.semibold(15)).foregroundStyle(GT.ink)
                        .frame(minHeight: 48)
                        .accessibilityIdentifier("settings-sound")
                    Divider()
                    Toggle(language.text("진동", "Haptics"), isOn: $hapticsOn)
                        .font(GT.semibold(15)).foregroundStyle(GT.ink)
                        .frame(minHeight: 48)
                        .accessibilityIdentifier("settings-haptics")
                    Divider()
                    reminderControls
                        .padding(.vertical, GT.Space.compact)
                }
                .font(GT.body(15)).tint(GT.cta)
                .padding(.horizontal, GT.Space.card)
                .padding(.vertical, GT.Space.compact)
                .gtCard()
                sectionHeader(language.text("학습 도움", "Learning help"))
                VStack(spacing: 0) {
                    Button { showFirstLesson = true } label: {
                        settingsRow("suit.spade.fill", language.text("시작 안내 다시 보기", "Replay the getting started guide"),
                            language.text("두 패를 비교하며 기본 규칙을 익혀요", "Compare two hands, learn the rule"), chevron: true)
                    }
                    .buttonStyle(GTPress())
                    Divider().padding(.leading, 56)
                    Button { showGuide = true } label: {
                        settingsRow("rectangle.stack", language.text("공부 방법", "How learning works"),
                            language.text("레슨과 복습이 이어지는 방식을 알아봐요", "See how lessons and reviews fit together"), chevron: true)
                    }
                    .buttonStyle(GTPress())
                    Divider().padding(.leading, 56)
                    // A sheet, not a push — the same way the 용어 chip in a reveal opens
                    // it. Pushing gave the glossary a system back button, the one piece
                    // of chrome the app cannot draw itself.
                    Button {
                        glossaryButtonFocused = false
                        showGlossary = true
                    } label: {
                        settingsRow("book.fill", language.text("용어집", "Glossary"),
                            language.text("포커 용어를 쉬운 말로 설명해요", "Poker terms in plain words"), chevron: true)
                    }
                    .buttonStyle(GTPress())
                    .accessibilityFocused($glossaryButtonFocused)
                    // 통계 and 첫 핸드 are gone. StatsView read the M1 per-drill stores
                    // that nothing writes any more, and 첫 핸드 is superseded by first
                    // run — 천천히 replays any concept's walkthrough on demand instead.
                }
                .gtCard()
                sectionHeader(language.text("진행 기록", "Progress data"))
                Button { showBackup = true } label: {
                    settingsRow("externaldrive", language.text("백업과 복원", "Backup and restore"),
                                language.text("파일로 보관하고, 불러오고, 초기화해요", "Export, import or reset progress"),
                                chevron: true)
                }
                .buttonStyle(GTPress())
                .gtCard()
                .accessibilityIdentifier("settings-backup")
                sectionHeader(language.text("정보", "About"))
                VStack(spacing: 0) {
                    Button { showResponsible = true } label: {
                        settingsRow("heart.text.square", language.text("책임감 있게 이용하기", "Play responsibly"),
                            language.text("도박 문제 상담 번호", "Problem-gambling helplines"), chevron: true)
                    }
                    .buttonStyle(GTPress())
                    .accessibilityIdentifier("settings-responsible")
                    Divider().padding(.leading, 56)
                    if isKorea {
                        Button { showRatingInfo = true } label: {
                            settingsRow("info.square", language.text("등급 정보", "Rating information"),
                                language.text("청소년이용불가 · ", "Rated 19 · ") + KoreanRating.classificationNumber,
                                chevron: true)
                        }
                        .buttonStyle(GTPress())
                        .accessibilityIdentifier("settings-rating")
                        Divider().padding(.leading, 56)
                    }
                    Link(destination: StoreLink.review) {
                        settingsRow("star.fill", language.text("App Store에 평가 남기기", "Rate on the App Store"),
                            language.text("별점만 남겨도 큰 도움이 돼요", "A star rating alone helps a lot"),
                            chevron: false, external: true)
                    }
                    .buttonStyle(GTPress())
                    .accessibilityIdentifier("settings-rate")
                    Divider().padding(.leading, 56)
                    ShareButton(app: StoreLink.app,
                                message: language.text("카드 앱 Glass Table로 홀덤을 배워 보세요.",
                                                       "Learn Hold'em with Glass Table.")) {
                        settingsRow("square.and.arrow.up", language.text("친구에게 알려 주기", "Tell a friend"),
                            language.text("App Store 링크를 보내요", "Send the App Store link"), chevron: false)
                    }
                    .buttonStyle(GTPress())
                    .accessibilityIdentifier("settings-share-app")
                    Divider().padding(.leading, 56)
                    Link(destination: Self.feedbackURL(in: language)) {
                        settingsRow("envelope.fill", language.text("피드백 보내기", "Send feedback"),
                            language.text("버그·아이디어를 메일로", "Email a bug or idea"),
                            chevron: false, external: true)
                    }
                    .buttonStyle(GTPress())
                    Divider().padding(.leading, 56)
                    Link(destination: Self.privacyURL) {
                        // arrow.up.right = leaves the app (Safari), unlike chevron rows.
                        settingsRow("doc.text", language.text("개인정보 처리방침", "Privacy policy"),
                            nil, chevron: false, external: true)
                    }
                    .buttonStyle(GTPress())
                    Divider().padding(.leading, 56)
                    Button { showLicense = true } label: {
                        settingsRow("doc.plaintext", language.text("오픈소스 라이선스", "Open-source licenses"),
                            "Pretendard · FSRS", chevron: true)
                    }
                    .buttonStyle(GTPress())
                    Divider().padding(.leading, 56)
                    HStack(spacing: 14) {
                        Image(systemName: "info.circle")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(GT.green).frame(width: 28)
                            .accessibilityHidden(true)
                        Text(language.text("버전", "Version")).font(GT.semibold(15)).foregroundStyle(GT.ink)
                        Spacer()
                        Text(version).font(GT.body(14)).foregroundStyle(GT.inkMuted)
                            .monospacedDigit()
                    }
                    .padding(GT.Space.card)
                }
                .gtCard()
            }
            .padding(.horizontal, GT.Space.edge)
            .gtTabBarClearance()
        }
        .background(FeltBackground())
        // Apply the saved choice to Settings and its presented detail sheets.
        .preferredColorScheme(appearance.colorScheme)
        .navigationDestination(isPresented: $showBackup) { BackupRestoreView().modifier(ProgressSaveNotice()) }
        .navigationDestination(isPresented: $showTableLook) { TableLookView().modifier(ProgressSaveNotice()) }
        .sheet(isPresented: $showGlossary, onDismiss: { glossaryButtonFocused = true }) { GlossaryView() }
        .sheet(isPresented: $showGuide) { NavigationStack { LearningGuideView() } }
        .sheet(isPresented: $showLicense) { NavigationStack { OpenSourceLicenseView() } }
        .sheet(isPresented: $showResponsible) { NavigationStack { ResponsiblePlayView() } }
        .sheet(isPresented: $showRatingInfo) { NavigationStack { RatingInfoView() } }
        .fullScreenCover(isPresented: $showFirstLesson) {
            FirstLessonView(context: .replay,
                            onFinish: { showFirstLesson = false },
                            onSkip: { showFirstLesson = false })
        }
        .onAppear {
            #if DEBUG
            if ProcessInfo.processInfo.environment["GT_DEMO_BACKUP"] == "1" {
                showBackup = true
            }
            // GT_DEMO_SETTINGS=1 GT_DEMO_GLOSSARY=1 — same reason as every other hook:
            // synthetic taps never reach Simulator content.
            if ProcessInfo.processInfo.environment["GT_DEMO_GLOSSARY"] != nil {
                showGlossary = true
            }
            if ProcessInfo.processInfo.environment["GT_DEMO_GUIDE"] != nil {
                showGuide = true
            }
            if ProcessInfo.processInfo.environment["GT_DEMO_RESPONSIBLE"] != nil {
                showResponsible = true
            }
            switch ProcessInfo.processInfo.environment["GT_DEMO_REMINDER"] {
            case "on": reminder.showPreview(enabled: true, refused: false)
            case "refused": reminder.showPreview(enabled: false, refused: true)
            default: break
            }
            #endif
        }
    }

    private var reminderTime: Binding<Date> {
        Binding {
            Calendar.current.date(bySettingHour: reminderMinutes / 60,
                                  minute: reminderMinutes % 60, second: 0, of: Date()) ?? Date()
        } set: { date in
            let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
            reminderMinutes = (parts.hour ?? 20) * 60 + (parts.minute ?? 0)
            if reminder.isEnabled { scheduleReminder() }
        }
    }

    private var reminderControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(isOn: Binding(get: { reminder.isEnabled }, set: { on in
                if on { scheduleReminder() } else { reminder.disable() }
            })) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(language.text("매일 알림", "Daily reminder"))
                        .font(GT.semibold(15)).foregroundStyle(GT.ink)
                    Text(language.text("하루 한 번, 정한 시간에 알려 드려요", "Once a day, at your chosen time"))
                        .font(GT.body(12)).foregroundStyle(GT.inkMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .tint(GT.cta)
            .frame(minHeight: 44)
            .accessibilityIdentifier("settings-reminder")
            if reminder.isEnabled {
                Divider()
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(language.text("알림 시간", "Time"))
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityHidden(true)
                        DatePicker(language.text("알림 시간", "Time"), selection: reminderTime,
                                   displayedComponents: .hourAndMinute)
                            .labelsHidden()
                            .accessibilityIdentifier("settings-reminder-time")
                    }
                    .font(GT.semibold(15)).foregroundStyle(GT.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    DatePicker(language.text("알림 시간", "Time"), selection: reminderTime,
                               displayedComponents: .hourAndMinute)
                        .font(GT.semibold(15)).foregroundStyle(GT.ink)
                        .accessibilityIdentifier("settings-reminder-time")
                }
            }
            if reminder.isRefused {
                Text(language.text("알림이 꺼져 있어요. 설정 앱에서 Glass Table 알림을 켜 주세요.",
                                   "Notifications are off. Allow them in the Settings app."))
                    .font(GT.body(12)).foregroundStyle(GT.inkMuted)
                    .fixedSize(horizontal: false, vertical: true)
                if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                    Link(destination: url) {
                        Text(language.text("설정 열기", "Open Settings")).gtOutlinedLabel()
                    }
                }
            }
        }
        .onChange(of: language) { _, _ in if reminder.isEnabled { scheduleReminder() } }
    }

    /// The notification text is fixed when scheduled, so a language change reschedules.
    private func scheduleReminder() {
        reminder.enable(minutes: reminderMinutes, language: language)
    }

}

fileprivate func settingsRow(_ icon: String, _ title: String, _ sub: String?,
                 chevron: Bool, external: Bool = false,
                 destructive: Bool = false) -> some View {
    HStack(spacing: 14) {
        Image(systemName: icon).font(.system(size: 16, weight: .semibold))
            .foregroundStyle(destructive ? GT.suitRed : GT.green).frame(width: 28)
            .accessibilityHidden(true)
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(GT.semibold(15)).foregroundStyle(GT.ink)
                .fixedSize(horizontal: false, vertical: true)
            if let sub {
                Text(sub).font(GT.body(12)).foregroundStyle(GT.inkMuted)
                    .lineSpacing(GT.Typography.bodyLineSpacing)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        Spacer(minLength: 0)
        if chevron || external {
            Image(systemName: external ? "arrow.up.right" : "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(GT.inkMuted)
                .accessibilityHidden(true)
        }
    }
    .padding(GT.Space.card)
    .contentShape(Rectangle())
}

/// Backup and restore (owner, 2026-12-02, Settings option A): the three file actions on
/// one page, with reset last and separate.
private struct BackupRestoreView: View {
    @Environment(\.learningLanguage) private var language
    @Environment(ProgressionModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var backup: BackupDocument?
    @State private var exportingBackup = false
    @State private var importingBackup = false
    @State private var importTask: Task<Void, Never>?
    @State private var importRequestID: UUID?
    @State private var isReadingImport = false
    @State private var confirmation: Confirmation?
    @State private var fileFailure: ProgressFileFailure?
    @State private var failureAfterConfirmation: ProgressFileFailure?

    private enum Confirmation: String, Identifiable {
        case replace, reset
        var id: String { rawValue }
    }

    @State private var pendingImport: PreparedProgressImport?
    @State private var selectedFilename = ""
    #if DEBUG
    @State private var openedDemoDecision = false
    #endif

    var body: some View {
        ScrollView {
            GTLandingStack {
                VStack(alignment: .leading, spacing: GT.Space.related) {
                    Text(language.text("백업과 복원", "Backup and restore")).font(GT.title(30)).foregroundStyle(GT.onFelt)
                        .accessibilityAddTraits(.isHeader)
                        .fixedSize(horizontal: false, vertical: true)
                    LessonPairedText(korean: ["기록은 이 기기에만 저장돼요.", "기기를 바꾸기 전에 백업 파일을 만들어 두세요."],
                                     english: ["Progress is saved only on this device.", "Export a backup before you change phones."])
                        .font(GT.body(14)).foregroundStyle(GT.onFeltSecondary)
                }
                VStack(spacing: 0) {
                    // The store file *is* the export format (spec §8.1). Without this
                    // row the recovery screen's 백업 불러오기 asks for a file the user
                    // never had a way to create.
                    Button {
                        do {
                            backup = BackupDocument(try model.exportData())
                            exportingBackup = true
                        } catch { fileFailure = .export }
                    } label: {
                        settingsRow("square.and.arrow.up", language.text("백업 만들기", "Export progress"),
                            language.text("진행 기록을 파일로 보관해요", "Save your progress as a file"), chevron: true)
                    }
                    .buttonStyle(GTPress())
                    .disabled(isReadingImport)
                    .accessibilityIdentifier("backup-export")
                    Divider().padding(.leading, 56)
                    // Without this row a backup was write-only: the recovery importer
                    // only appears once the store is *corrupt*, so a healthy reset or
                    // a new phone had no way back in — review finding on e059ec6.
                    Button {
                        pendingImport = nil
                        importingBackup = true
                    } label: {
                        settingsRow("square.and.arrow.down", language.text("백업 불러오기", "Import backup"),
                            isReadingImport
                                ? language.text("파일을 확인하고 있어요", "Checking the file…")
                                : language.text("저장한 파일에서 기록을 가져와요", "Restore progress from a saved file"),
                            chevron: true)
                    }
                    .buttonStyle(GTPress())
                    .disabled(isReadingImport)
                    .accessibilityIdentifier("backup-import")
                    .fileImporter(isPresented: $importingBackup,
                                  allowedContentTypes: [.json]) { result in
                        switch result {
                        case let .success(url):
                            readImport(url)
                        case let .failure(error):
                            if !ProgressFileFailure.isCancellation(error) {
                                fileFailure = .read
                            }
                        }
                    }

                }
                .gtCard()
                // Reset stays last and apart from the file actions.
                VStack(spacing: 0) {
                    Button { confirmation = .reset } label: {
                        settingsRow("arrow.counterclockwise", language.text("진행 초기화", "Reset progress"),
                            language.text("모든 기록을 지우고 처음부터", "Erase all progress and start over"),
                            chevron: true, destructive: true)
                    }
                    .buttonStyle(GTPress())
                    .disabled(isReadingImport)
                    .accessibilityIdentifier("backup-reset")
                }
                .gtCard()
            }
            .gtTabBarClearance()
        }
        .background(FeltBackground())
        .gtChrome(leading: {
            ChromeButton.back(language.text("설정으로", "Back to Settings")) { dismiss() }
                .accessibilityIdentifier("backup-back")
        })
        .fileExporter(isPresented: $exportingBackup, document: backup,
                      contentType: .json,
                      defaultFilename: "glass-table-backup") { result in
            backup = nil
            if case let .failure(error) = result,
               (error as NSError).code != NSUserCancelledError {
                fileFailure = .export
            }
        }
        #if DEBUG
        .onAppear {
            let env = ProcessInfo.processInfo.environment
            guard !openedDemoDecision, env["GT_TEST_STORE_ID"].flatMap(UUID.init(uuidString:)) != nil,
                  let decision = env["GT_DEMO_BACKUP_DECISION"] else { return }
            openedDemoDecision = true
            switch decision {
            case "import":
                pendingImport = PreparedProgressImport(state: model.state, expectedEpoch: model.epoch,
                                                       expectedRevision: model.state.revision)
                selectedFilename = "glass-table-backup.json"
                confirmation = .replace
            case "reset":
                confirmation = .reset
            case "invalid-file":
                fileFailure = .importing(StoreError.notDecodable)
            default:
                break
            }
        }
        #endif
        .fullScreenCover(item: $confirmation, onDismiss: {
            pendingImport = nil
            selectedFilename = ""
            fileFailure = failureAfterConfirmation
            failureAfterConfirmation = nil
        }) { kind in
            confirmationPage(kind)
        }
        .fullScreenCover(item: $fileFailure) { failure in
            BackupDecisionPage(
                title: ProgressFileFailure.title(in: language),
                detail: failure.message(in: language),
                dismissTitle: language.text("확인", "OK"), onDismiss: { fileFailure = nil }
            )
        }
        .onDisappear {
            importRequestID = nil
            importTask?.cancel()
            importTask = nil
            isReadingImport = false
        }
    }

    private func confirmationPage(_ kind: Confirmation) -> some View {
        let replacing = kind == .replace
        return BackupDecisionPage(
            title: replacing
                ? language.text("지금 기록을 백업 내용으로 바꿀까요?", "Replace your progress with this backup?")
                : language.text("모든 진행 기록을 지울까요?", "Delete all progress?"),
            detail: replacing
                ? language.text("지금까지의 진행이 백업 시점의 기록으로 돌아가요.",
                                "Your progress returns to the saved point.")
                : language.text("되돌릴 수 없어요. 남겨두고 싶으면 먼저 백업을 만들어 두세요.",
                                "This cannot be undone. Export a backup first if you want to keep a copy."),
            fileName: replacing ? selectedFilename : nil,
            dismissTitle: language.text("취소", "Cancel"),
            destructiveTitle: replacing
                ? language.text("백업으로 바꾸기", "Replace with backup")
                : language.text("전부 지우고 처음부터", "Delete progress and start over"),
            onDismiss: { confirmation = nil },
            onConfirm: { confirm(kind) }
        )
    }

    private func confirm(_ kind: Confirmation) {
        guard confirmation == kind else { return }
        defer { confirmation = nil }
        switch kind {
        case .replace:
            guard let prepared = pendingImport else { return }
            do { try model.importPrepared(prepared) }
            catch { failureAfterConfirmation = .importing(error) }
        case .reset:
            do { try model.resetProgress() }
            catch { failureAfterConfirmation = .reset }
        }
    }

    private func readImport(_ url: URL) {
        importTask?.cancel()
        let requestID = UUID()
        importRequestID = requestID
        isReadingImport = true
        let expectedEpoch = model.epoch
        let expectedRevision = model.state.revision
        importTask = Task {
            defer {
                if importRequestID == requestID {
                    isReadingImport = false
                    importTask = nil
                }
            }
            do {
                let prepared = try await ProgressFileReader.readAndValidate(
                    url, expectedEpoch: expectedEpoch, expectedRevision: expectedRevision)
                guard importRequestID == requestID else { return }
                pendingImport = prepared
                selectedFilename = url.lastPathComponent
                confirmation = .replace
            } catch {
                guard importRequestID == requestID,
                      !ProgressFileFailure.isCancellation(error) else { return }
                fileFailure = error is StoreError ? .importing(error) : .read
            }
        }
    }
}

private struct BackupDecisionPage: View {
    let title: String
    let detail: String
    var fileName: String?
    let dismissTitle: String
    var destructiveTitle: String?
    let onDismiss: () -> Void
    var onConfirm: (() -> Void)?

    var body: some View {
        ScrollView {
            GTLandingStack {
                VStack(alignment: .leading, spacing: GT.Space.related) {
                    Text(title).font(GT.title(30)).accessibilityAddTraits(.isHeader)
                    Text(detail).font(GT.body(17)).foregroundStyle(GT.inkSecondary)
                    if let fileName, !fileName.isEmpty {
                        Text(fileName).font(GT.semibold(15)).foregroundStyle(GT.inkSecondary)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                VStack(spacing: GT.Space.related) {
                    action(dismissTitle, id: "backup-decision-cancel", action: onDismiss)
                    if let destructiveTitle, let onConfirm {
                        action(destructiveTitle, id: "backup-decision-confirm", role: .destructive, action: onConfirm)
                    }
                }
            }
            .padding(.vertical, GT.Space.screen)
        }
        .foregroundStyle(GT.ink)
        .background(FeltBackground())
        .accessibilityAction(.escape) { onDismiss() }
    }

    private func action(_ title: String, id: String, role: ButtonRole? = nil,
                        action: @escaping () -> Void) -> some View {
        Button(role: role, action: action) {
            Text(title).font(GT.semibold(17))
                .foregroundStyle(role == .destructive ? GT.suitRed : GT.ink)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(GT.Space.related)
                .frame(maxWidth: .infinity, minHeight: 44)
                .gtCard()
        }
        .buttonStyle(GTPress())
        .accessibilityIdentifier(id)
    }
}

/// Helplines for anyone for whom gambling has become a problem. The app itself never
/// takes money; this page exists because poker is gambling elsewhere.
private struct ResponsiblePlayView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.learningLanguage) private var language

    private struct Helpline: Identifiable {
        let id: String
        let region: (ko: String, en: String)
        let number: String
        let url: URL
    }

    private let helplines = [
        Helpline(id: "kr", region: ("한국", "Korea"), number: "1336",
                 url: URL(string: "tel:1336")!),
        Helpline(id: "us", region: ("미국", "United States"), number: "1-800-GAMBLER",
                 url: URL(string: "tel:18004262537")!),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(language.text("책임감 있게 이용하기", "Play responsibly"))
                    .font(GT.title(26)).foregroundStyle(GT.onFelt)
                Text(language.text("Glass Table은 포커를 배우는 앱이에요. 실제 돈을 걸 수 없고, 칩은 연습용이에요.",
                                   "Glass Table teaches poker. You can't bet real money here; the chips are for practice."))
                    .font(GT.body(16)).foregroundStyle(GT.onFeltSecondary)
                    .lineSpacing(GT.Typography.bodyLineSpacing)
                    .fixedSize(horizontal: false, vertical: true)
                Text(language.text("도박 때문에 본인이나 가까운 사람이 힘들다면, 아래 상담 기관에 연락해 도움을 받아 보세요.",
                                   "If gambling is hurting you or someone close to you, reach out to a helpline below."))
                    .font(GT.body(16)).foregroundStyle(GT.onFeltSecondary)
                    .lineSpacing(GT.Typography.bodyLineSpacing)
                    .fixedSize(horizontal: false, vertical: true)
                VStack(spacing: 0) {
                    ForEach(helplines) { line in
                        if line.id != helplines.first?.id { Divider().padding(.leading, 16) }
                        Link(destination: line.url) {
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(language.text(line.region.ko, line.region.en))
                                        .font(GT.body(13)).foregroundStyle(GT.inkMuted)
                                    Text(line.number).font(GT.semibold(18)).foregroundStyle(GT.ink)
                                }
                                Spacer()
                                Image(systemName: "phone.fill")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(GT.green)
                            }
                            .padding(GT.Space.card).contentShape(Rectangle())
                        }
                        .buttonStyle(GTPress())
                        .accessibilityLabel(language.text("\(line.region.ko) 상담 \(line.number)에 전화",
                                                          "Call \(line.region.en) helpline \(line.number)"))
                        .accessibilityIdentifier("helpline-\(line.id)")
                    }
                }
                .gtCard()
            }
            .gtContentEdge()
        }
        .background(FeltBackground())
        .gtChrome(leading: { ChromeButton.close { dismiss() } })
        .gtSheetSurface()
    }
}

private struct OpenSourceLicenseView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.learningLanguage) private var language
    private func license(named name: String) -> String {
        guard let url = Bundle.main.url(forResource: name, withExtension: "txt"),
              let text = try? String(contentsOf: url, encoding: .utf8) else {
            return language.text("라이선스 문서를 열 수 없어요. 설정의 피드백으로 알려 주세요.",
                                 "The license file couldn't be opened. Please report it with Feedback in Settings.")
        }
        return text
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text(language.text("오픈소스 라이선스", "Open-source licenses"))
                    .font(GT.title(26)).foregroundStyle(GT.onFelt)
                Text("Pretendard").font(GT.semibold(17)).foregroundStyle(GT.onFelt)
                Text(license(named: "Pretendard-LICENSE"))
                    .font(GT.body(14)).foregroundStyle(GT.onFeltSecondary)
                    .textSelection(.enabled)
                Text("FSRS").font(GT.semibold(17)).foregroundStyle(GT.onFelt)
                Text(license(named: "FSRS-LICENSE"))
                    .font(GT.body(14)).foregroundStyle(GT.onFeltSecondary)
                    .textSelection(.enabled)
            }.gtContentEdge()
        }
        .background(FeltBackground())
        .gtChrome(leading: { ChromeButton.close { dismiss() } })
        .gtSheetSurface()
    }
}

/// Wraps the store's bytes for `fileExporter`. Write-only — reading a backup happens
/// through the fileImporters (Settings row, recovery screen), not through this type.
private struct BackupDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.json]
    let data: Data
    init(_ data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

#Preview { NavigationStack { SettingsView() } }
