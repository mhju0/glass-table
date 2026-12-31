// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import Foundation

/// Review eligibility uses instants; future labels use the learner's calendar.
public enum ReviewTiming {
    public static func text(due: Date, now: Date, calendar: Calendar = .current,
                            language: LearningLanguage) -> String {
        if due <= now { return language.text("지금 복습", "review now") }
        if calendar.isDate(due, inSameDayAs: now) {
            return language.text("오늘 이따가 복습", "review later today")
        }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now),
           calendar.isDate(due, inSameDayAs: tomorrow) {
            return language.text("내일 복습", "review tomorrow")
        }
        let day = DayKey(due, calendar: calendar).text(in: language, today: DayKey(now, calendar: calendar))
        return language.text("\(day) 복습", "review \(day)")
    }
}
