// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import GlassTableEngine

/// Whole-number percentages for everything a learner reads (D74).
///
/// Grading always uses the unrounded value; these helpers only decide what is printed.
/// Three guards keep rounding from looking like a mistake:
/// - shares of one whole add to exactly 100 (`partition`),
/// - answer options never collapse into the same number (`distinctTexts`),
/// - a real but tiny share never reads as 0 or 100 (`text`).
public enum WholePercent {
    /// "67" for 67.1. A value strictly between 0 and 0.5 reads "<1"; one strictly
    /// between 99.5 and 100 reads ">99", so an impossible-looking 0% or 100% never appears.
    public static func text(_ percent: Double) -> String {
        guard percent.isFinite else { return "0" }
        if percent > 0, percent < 0.5 { return "<1" }
        if percent < 100, percent >= 99.5 { return ">99" }
        return String(Int(percent.rounded()))
    }

    /// The rest of a share already printed with `text`, so the pair reads as exactly 100:
    /// 37.5 prints as 38 and its rest as 62, never 63.
    public static func complementText(_ percent: Double) -> String {
        guard percent.isFinite else { return "100" }
        if percent > 0, percent < 0.5 { return ">99" }
        if percent < 100, percent >= 99.5 { return "<1" }
        return String(100 - Int(percent.rounded()))
    }

    /// Whole numbers for parts of one whole, in the given order, that add to exactly `whole`
    /// when any part is non-zero (largest-remainder rounding; ties go to the earlier part).
    /// A non-zero part never rounds to 0: it takes 1 from the largest part instead.
    public static func partition(_ parts: [Double], of whole: Int = 100) -> [Int] {
        let clean = parts.map { $0.isFinite && $0 > 0 ? $0 : 0 }
        let total = clean.reduce(0, +)
        guard total > 0 else { return clean.map { _ in 0 } }
        let scaled = clean.map { $0 / total * Double(whole) }
        var result = scaled.map { Int($0.rounded(.down)) }
        let missing = whole - result.reduce(0, +)
        let order = scaled.indices.sorted {
            let a = scaled[$0] - Double(result[$0]), b = scaled[$1] - Double(result[$1])
            return a == b ? $0 < $1 : a > b
        }
        for index in order.prefix(missing) { result[index] += 1 }
        for index in result.indices where clean[index] > 0 && result[index] == 0 {
            guard let donor = result.indices.max(by: { result[$0] < result[$1] }),
                  result[donor] > 1 else { continue }
            result[donor] -= 1
            result[index] = 1
        }
        return result
    }

    /// Texts for answer options shown side by side. Whole numbers, unless two different
    /// values would print the same; then every option keeps one decimal.
    public static func distinctTexts(_ values: [Double]) -> [String] {
        let whole = values.map(text)
        var seen: [String: Double] = [:]
        for (value, label) in zip(values, whole) {
            if let other = seen[label], other != value { return values.map(oneDecimal) }
            seen[label] = value
        }
        return whole
    }

    /// Two numbers the learner compares (needed share against own share). Whole numbers,
    /// unless rounding would make different values look equal or put them in the wrong
    /// order; then one decimal, or two if one is still not enough.
    public static func comparedTexts(_ a: Double, _ b: Double) -> (String, String) {
        for digits in 0...2 {
            let scale = pow10(digits)
            let ra = (a * scale).rounded(), rb = (b * scale).rounded()
            let misleading = (a != b && ra == rb) || (a < b && ra > rb) || (a > b && ra < rb)
            if !misleading {
                return digits == 0 ? (text(a), text(b)) : (fixed(a, digits), fixed(b, digits))
            }
        }
        return (fixed(a, 2), fixed(b, 2))
    }

    private static func pow10(_ digits: Int) -> Double { digits == 0 ? 1 : digits == 1 ? 10 : 100 }

    static func fixed(_ x: Double, _ digits: Int) -> String {
        let scaled = Int((x * pow10(digits)).rounded())
        guard digits > 0 else { return String(scaled) }
        let sign = scaled < 0 ? "-" : ""
        let magnitude = abs(scaled), unit = Int(pow10(digits))
        let fraction = String(magnitude % unit)
        return sign + String(magnitude / unit) + "." + String(repeating: "0", count: digits - fraction.count) + fraction
    }

    static func oneDecimal(_ x: Double) -> String { fixed(x, 1) }
}

extension RangeOnBoard {
    /// The five shares as whole percents that add to 100. The three pair groups add to
    /// `pairOrBetter` as `text` prints it, because the answer and the bar stand together.
    public var wholeShares: [MadeHand: Int] {
        let pairs: [MadeHand] = [.weakPair, .topPair, .strong], rest: [MadeHand] = [.air, .draw]
        let paired = pairOrBetter == 0 ? 0 : pairOrBetter == 1 ? 100
            : min(99, max(1, Int((pairOrBetter * 100).rounded())))
        let whole = WholePercent.partition(pairs.map(share), of: paired)
            + WholePercent.partition(rest.map(share), of: 100 - paired)
        return Dictionary(uniqueKeysWithValues: zip(pairs + rest, whole))
    }
}
