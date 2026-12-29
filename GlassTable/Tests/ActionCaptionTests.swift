// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import Testing
import UIKit
@testable import GlassTable

@MainActor
struct ActionCaptionTests {
    /// The label draws its own string, so it needs the joiner. VoiceOver and UI tests read the plain words.
    @Test func aNumberStaysWithTheWordAfterIt() {
        let label = UILabel()
        NativeActionCaption(text: "네 명 · 20번째 핸드", font: .systemFont(ofSize: 15), ink: .black,
                            locale: "ko", direction: .leftToRight, identifier: nil).configure(label)

        #expect(label.text == "네 명 · 20\u{2060}번째 핸드")
        #expect(label.accessibilityLabel == "네 명 · 20번째 핸드")
    }
}
