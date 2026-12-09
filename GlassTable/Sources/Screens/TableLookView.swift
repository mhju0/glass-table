// Copyright (c) 2026 Michael Ju (github.com/mhju0)
import SwiftUI
import GlassTableEngine
import GlassTableDrills

/// D77: "테이블 꾸미기". Five felts, each opened by saved mastery evidence that is visible
/// from the start. A locked felt names what opens it and cannot be chosen. The choice is
/// a device preference, so importing or resetting progress never changes it.
struct TableLookView: View {
    @Environment(\.learningLanguage) private var language
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.dismiss) private var dismiss
    @Environment(ProgressionModel.self) private var model
    @AppStorage(TableFelt.storageKey) private var stored = TableFelt.green.rawValue

    private var current: TableFelt { TableFelt.resolved(stored, in: model.state) }

    var body: some View {
        ScrollView {
            GTLandingStack {
                VStack(alignment: .leading, spacing: GT.Space.related) {
                    Text(language.text("테이블 꾸미기", "Table look")).font(GT.title(30)).foregroundStyle(GT.onFelt)
                        .accessibilityAddTraits(.isHeader)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(language.text("펠트는 연습으로 쌓은 기록으로 열려요. 조건은 처음부터 보여요.",
                                       "Felts open from the practice you have recorded. Every condition is shown from the start."))
                        .font(GT.body(14)).foregroundStyle(GT.onFeltSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                preview
                VStack(spacing: 10) {
                    ForEach(TableFelt.allCases, id: \.self) { felt in row(felt) }
                }
                Text(language.text("뒷면은 고른 펠트의 짙은 색을 따라가요. 카드 앞면은 바뀌지 않아요.",
                                   "The card back follows the felt's dark shade. Card faces never change."))
                    .font(GT.body(13)).foregroundStyle(GT.onFeltSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .gtTabBarClearance()
        .background(FeltBackground())
        .toolbar(.hidden, for: .tabBar)
        .gtChrome(leading: {
            ChromeButton.back(language.text("설정으로", "Back to Settings")) { dismiss() }
                .accessibilityIdentifier("table-look-back")
        })
    }

    private var preview: some View {
        let shape = RoundedRectangle(cornerRadius: GT.Radius.panel, style: .continuous)
        return HStack(spacing: 6) {
            PlayingCardView(card: Card(rank: 2, suit: 0), size: 54, faceDown: true)
            PlayingCardView(card: Card(rank: 2, suit: 0), size: 54, faceDown: true)
            Spacer(minLength: 8)
            PlayingCardView(card: Card(rank: 13, suit: 3), size: 54)
            PlayingCardView(card: Card(rank: 9, suit: 2), size: 54)
        }
        .padding(GT.Space.card)
        .frame(maxWidth: .infinity)
        .background { shape.fill(current.gradient()) }
        .overlay { shape.strokeBorder(current.railColor, lineWidth: 3) }
        .environment(\.tableFelt, current)
        .accessibilityHidden(true)
        .accessibilityIdentifier("table-look-preview")
    }

    private func row(_ felt: TableFelt) -> some View {
        let open = felt.isUnlocked(in: model.state)
        let selected = felt == current
        let shape = RoundedRectangle(cornerRadius: GT.Radius.panel, style: .continuous)
        let requirement = felt.requirement(in: language)
        let state = selected ? language.text("지금 쓰는 펠트", "In use")
            : open ? language.text("열려 있어요", "Open") : requirement
        return Button {
            stored = felt.rawValue
        } label: {
            HStack(spacing: GT.Space.related) {
                swatch(felt).opacity(open ? 1 : 0.55)
                VStack(alignment: .leading, spacing: 2) {
                    Text(felt.title(in: language)).font(GT.semibold(16)).foregroundStyle(GT.ink)
                    Text(state)
                        .font(GT.body(13)).foregroundStyle(GT.inkSecondary)
                        .lineSpacing(GT.Typography.bodyLineSpacing)
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Image(systemName: selected ? "checkmark.circle.fill" : open ? "circle" : "lock.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(selected ? GT.green : GT.inkMuted)
                    .accessibilityHidden(true)
            }
            .padding(GT.Space.card)
            .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
            .contentShape(shape)
            .background(GT.surface, in: shape)
            .overlay(shape.strokeBorder(selected ? GT.green : GT.border, lineWidth: selected ? 2 : 1))
        }
        .buttonStyle(GTPress())
        .disabled(!open)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(felt.title(in: language)), \(state)")
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("felt-\(felt.rawValue)")
    }

    private func swatch(_ felt: TableFelt) -> some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        return shape.fill(felt.gradient())
            .overlay(shape.strokeBorder(felt.railColor, lineWidth: 2))
            .overlay(shape.strokeBorder(GT.onTable.opacity(0.2), lineWidth: 1).padding(2))
            .frame(width: 56, height: 40)
            .accessibilityHidden(true)
    }
}
