// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import SwiftUI
import GlassTableDrills

/// Attach to every page and session cover so a failed answer save stays visible
/// where the user is practicing, without dismissing their current question.
/// A page pushed over another one needs its own: the first page's notice is hidden
/// under it, and one on the `NavigationStack` covers its header and its way back.
struct ProgressSaveNotice: ViewModifier {
    @Environment(ProgressionModel.self) private var model
    @Environment(\.learningLanguage) private var language

    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .top, spacing: 0) {
            if model.saveError != nil {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Label(language.text("기록을 저장하지 못했어요", "Progress was not saved"),
                              systemImage: "exclamationmark.triangle")
                            .font(GT.semibold(13))
                        Spacer(minLength: 8)
                        Button { model.retrySave() } label: {
                            Text(language.text("다시 저장", "Retry save"))
                                .font(GT.semibold(13))
                                .padding(.horizontal, 12).frame(minHeight: 44)
                                .background(GT.surface, in: Capsule())
                                .overlay(Capsule().strokeBorder(GT.borderStrong, lineWidth: 1))
                        }
                        .buttonStyle(GTPress())
                    }
                    Text(language.text(
                        "최근 진행이 아직 저장되지 않았어요. 앱을 닫기 전에 다시 저장하거나 설정에서 백업을 만들어 주세요.",
                        "Recent progress is still unsaved. Retry before closing the app, or export a backup in Settings."))
                        .font(GT.body(12))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .foregroundStyle(GT.ink)
                .padding(.horizontal, GT.Space.edge).padding(.bottom, 12)
                .background(GT.glass)
            }
        }
    }
}

struct ProgressFileFailure: Identifiable {
    /// Above every message: reading, saving, restoring and resetting can each fail.
    static func title(in language: LearningLanguage) -> String {
        language.text("작업을 마치지 못했어요", "That didn't work")
    }

    let id = UUID()
    let message: String
    let englishMessage: String

    func message(in language: LearningLanguage) -> String {
        language.text(message, englishMessage)
    }

    static let read = Self(
        message: "파일을 읽지 못했어요. 파일에 접근할 수 있는지 확인한 뒤 다시 시도해 주세요.",
        englishMessage: "The file could not be read. Check access to it and try again.")
    static let export = Self(
        message: "백업 파일을 저장하지 못했어요. 저장 공간과 저장 위치를 확인한 뒤 다시 시도해 주세요.",
        englishMessage: "The backup wasn't saved. Check the folder and free space, then try again.")
    static let reset = Self(
        message: "기록을 저장하지 못해 초기화하지 않았어요. 저장 공간을 확인한 뒤 다시 시도해 주세요.",
        englishMessage: "Saving failed, so nothing was reset. Check free space and try again.")

    static func isCancellation(_ error: Error) -> Bool {
        let cocoa = error as NSError
        return error is CancellationError
            || (cocoa.domain == NSCocoaErrorDomain && cocoa.code == NSUserCancelledError)
    }

    static func importing(_ error: Error) -> Self {
        switch error as? ProgressCommandError {
        case .staleImport:
            return Self(message: "확인하는 동안 기록이 바뀌어 불러오지 않았어요. 파일을 다시 선택해 주세요.",
                        englishMessage: "Your progress changed, so nothing was replaced. Select the file again.")
        case .unsavedProgress:
            return Self(message: "아직 저장하지 못한 기록이 있어 불러오지 않았어요. 먼저 ‘다시 저장’을 눌러 주세요.",
                        englishMessage: "Nothing was replaced. Save your progress with “Retry save” first.")
        case nil: break
        }
        switch error as? StoreError {
        case .notDecodable:
            return Self(message: "Glass Table에서 만든 백업 파일(JSON)인지 확인해 주세요. 지금 기록은 그대로예요.",
                        englishMessage: "Choose a JSON file exported by Glass Table. Your current progress has not changed.")
        case .unsupportedSchemaVersion:
            return Self(message: "더 새로운 버전의 백업이에요. 앱을 업데이트한 뒤 불러와 주세요. 지금 기록은 그대로예요.",
                        englishMessage: "This backup is from a newer version. Update the app, then try again. Nothing changed.")
        case .invalidProgress:
            return Self(message: "백업 안의 기록 값이 올바르지 않아요. 다른 백업을 선택해 주세요. 지금 기록은 그대로예요.",
                        englishMessage: "The backup has invalid values. Choose another one. Your progress is unchanged.")
        case let .fileTooLarge(maximumBytes):
            return Self(message: "백업 파일이 너무 커요. \(maximumBytes / 1_048_576)MB 이하만 불러올 수 있어요. 지금 기록은 그대로예요.",
                        englishMessage: "This backup is over the \(maximumBytes / 1_048_576) MB limit. Your progress is unchanged.")
        case nil:
            return Self(message: "백업을 저장하지 못해 기록을 바꾸지 않았어요. 저장 공간을 확인한 뒤 다시 시도해 주세요.",
                        englishMessage: "The backup didn't save, so nothing was replaced. Check storage and try again.")
        }
    }
}
