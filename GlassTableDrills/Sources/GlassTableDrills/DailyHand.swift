// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import GlassTableEngine

/// Today's hand (D78): one call-or-fold spot per calendar day, the same on every device.
///
/// The seed is a stable hash of the day's text, never `hashValue` (which changes between
/// launches), so two phones on the same date deal the same cards offline. The answer is
/// not graded into skills or review: only the solved day is kept.
public enum DailyHand {
    /// Solved days kept in the progress file, newest last (schema 23).
    public static let solvedDaysCap = 60

    /// FNV-1a over the UTF-8 bytes, 64-bit.
    static func fnv1a64(_ text: String) -> UInt64 {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x0000_0100_0000_01B3
        }
        return hash
    }

    /// The day's seed: its hash mixed once through `SplitMix64`.
    public static func seed(for day: DayKey) -> UInt64 {
        var rng = SplitMix64(seed: fnv1a64(day.raw))
        return rng.next()
    }

    public static func spot(for day: DayKey) -> CallFoldSpot {
        CallFoldSpotGenerator.spot(baseSeed: seed(for: day), index: 0)
    }
}
