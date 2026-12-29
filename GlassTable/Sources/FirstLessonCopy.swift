// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import Foundation
import GlassTableDrills

/// Bilingual copy keys for the opening guide.
enum FirstLessonCopy {
    enum Key {
        case title, skip, close, startWelcome
        case sharedCards, heroCards, villainCards, selectWinnerHint
        case correctTitle, retryTitle
        case myPick, rightAnswer, pickCorrect, pickWrong
        case beginCourse, returnToLearning, responsibleNote
    }

    static func text(_ key: Key, in language: LearningLanguage) -> String {
        switch key {
        case .title: language.text(title, "Getting started")
        case .skip: language.text(skip, "Skip guide")
        case .close: language.text(close, "Close")
        case .startWelcome: language.text(startWelcome, "Try the example")
        case .sharedCards: language.text(sharedCards, "Shared cards")
        case .heroCards: language.text(heroCards, "Your cards")
        case .villainCards: language.text(villainCards, "Opponent's cards")
        case .selectWinnerHint: language.text(selectWinnerHint, "Choose this hand as the winner")
        case .correctTitle: language.text(correctTitle, "You got it")
        case .retryTitle: language.text(retryTitle, "Not quite")
        case .myPick: language.text(myPick, "Your answer")
        case .rightAnswer: language.text(rightAnswer, "Correct answer")
        case .pickCorrect: language.text(pickCorrect, "Your answer, correct")
        case .pickWrong: language.text(pickWrong, "Your answer, incorrect")
        case .beginCourse: language.text(beginCourse, "Start the first lesson")
        case .returnToLearning: language.text(returnToLearning, "Back to Learn")
        case .responsibleNote: language.text(responsibleNote, "Need help with gambling? Settings has helplines.")
        }
    }
    static let title = String(localized: "firstLesson.title",
                              defaultValue: "시작 안내",
                              comment: "Title of the first-run guide")
    static let skip = String(localized: "firstLesson.action.skip",
                             defaultValue: "안내 건너뛰기",
                             comment: "Skip the optional first-run guide")
    static let close = String(localized: "firstLesson.action.close",
                              defaultValue: "닫기",
                              comment: "Close a replay of the first lesson")
    static let startWelcome = String(localized: "firstLesson.action.startWelcome",
                                     defaultValue: "예시 살펴보기")
    static let sharedCards = String(localized: "firstLesson.label.sharedCards",
                                    defaultValue: "공용 카드")
    static let heroCards = String(localized: "firstLesson.label.heroCards",
                                  defaultValue: "내 카드")
    static let villainCards = String(localized: "firstLesson.label.villainCards",
                                     defaultValue: "상대 카드")
    static let selectWinnerHint = String(localized: "firstLesson.choice.accessibilityHint",
                                         defaultValue: "이 패를 승자로 선택")
    static let correctTitle = String(localized: "firstLesson.feedback.correctTitle",
                                     defaultValue: "맞았어요")
    static let retryTitle = String(localized: "firstLesson.feedback.retryTitle",
                                   defaultValue: "아쉬워요")
    static let myPick = String(localized: "firstLesson.feedback.myPick",
                               defaultValue: "선택한 답")
    static let rightAnswer = String(localized: "firstLesson.feedback.rightAnswer",
                                    defaultValue: "정답")
    static let pickCorrect = String(localized: "firstLesson.feedback.pickCorrect",
                                    defaultValue: "선택한 답, 맞았어요")
    static let pickWrong = String(localized: "firstLesson.feedback.pickWrong",
                                  defaultValue: "선택한 답, 틀렸어요")
    static let beginCourse = String(localized: "firstLesson.action.beginCourse",
                                    defaultValue: "첫 레슨 시작")
    static let returnToLearning = String(localized: "firstLesson.action.returnToLearning",
                                         defaultValue: "배우기로 돌아가기")
    static let responsibleNote = String(localized: "firstLesson.introduction.responsibleNote",
                                        defaultValue: "도박이 부담된다면 설정에서 상담 번호를 볼 수 있어요.")
}
