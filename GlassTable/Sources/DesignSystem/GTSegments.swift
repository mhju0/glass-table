// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import SwiftUI

/// A few views of the same thing, one of them open. The labels sit side by side while each
/// fits on one line and stack when they do not, so a word never breaks inside a segment.
struct GTSegments<Item: Hashable>: View {
    @Environment(\.dynamicTypeSize) private var textSize
    let items: [Item]
    let selection: Item
    let title: (Item) -> String
    let identifier: (Item) -> String
    let onSelect: (Item) -> Void

    var body: some View {
        Group {
            if textSize.isAccessibilitySize {
                VStack(spacing: 4) { segments(wraps: true) }
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 4) { segments(wraps: false) }
                    VStack(spacing: 4) { segments(wraps: true) }
                }
            }
        }
        .padding(4)
        .background(GT.glass, in: RoundedRectangle(cornerRadius: GT.Radius.control + 4, style: .continuous))
    }

    private func segments(wraps: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: GT.Radius.control, style: .continuous)
        return ForEach(items, id: \.self) { item in
            let selected = item == selection
            Button { onSelect(item) } label: {
                Text(title(item)).font(GT.semibold(15))
                    .fixedSize(horizontal: !wraps, vertical: true)
                    .foregroundStyle(selected ? GT.actionInk : GT.onFelt)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(selected ? GT.actionFill : Color.clear, in: shape)
                    .contentShape(shape)
            }
            .buttonStyle(GTPress())
            .accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityIdentifier(identifier(item))
        }
    }
}
