#if os(iOS)
import SwiftUI

extension CollectionView {
    /// The iPhone's gallery or list of the shown printings; the Mac's is in `CollectionView`.
    func rows(_ shown: [CollectionEntry], listed: CollectionContent, picked: [CollectionEntry]?) -> some View {
        let isList = model.collectionViewMode == .rows
        return ScrollView {
            if isList {
                CollectionRows(entries: shown, listed: listed, state: state)
            } else {
                GalleryGrid(minimum: Theme.plainCellMinWidth) {
                    ForEach(shown) { entry in
                        PrintingCell(entry: entry, selection: listed.selection(of: entry, game: state.gameID), selected: $state.selected)
                            .accessibilityIdentifier("collection-cell-\(entry.row.productID)-\(entry.row.finish)")
                            .contextMenu {
                                OwnedStepItems(count: entry.row.count, canChange: model.library.canChange(game: state.gameID)) {
                                    model.library.addCopies($0, game: state.gameID, key: entry.id, name: entry.product?.name ?? entry.row.name)
                                }
                            }
                    }
                }
            }
        }
        .keepsPlace($state.scrolledTo)
        .accessibilityIdentifier("collection-gallery")
        .followsSelection(shown, columns: isList ? 1 : nil, selected: $state.selected) { listed.selection(of: $0, game: state.gameID) }
    }
}

/// The Collection's list on the iPhone: a row per printing, with its count.
struct CollectionRows: View {
    let entries: [CollectionEntry]
    let listed: CollectionContent
    @Bindable var state: CollectionScreenState

    var body: some View {
        LazyVStack(spacing: 0) {
            ForEach(entries) { entry in
                CollectionListRow(entry: entry, selection: listed.selection(of: entry, game: state.gameID), selected: $state.selected)
            }
        }
        .scrollTargetLayout()
        .padding(.horizontal, Theme.margin)
    }
}

/// Picture, name and price; under them the set, number and finish; the count control at the right. The part that selects
/// covers the row and the control lies on top, so a tap on `−` or `+` never selects. A pending printing cannot be selected.
struct CollectionListRow: View {
    let entry: CollectionEntry
    let selection: CardSelection?
    @Binding var selected: CardSelection?
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize

    private var key: String { "\(entry.row.productID)-\(entry.row.finish)" }

    var body: some View {
        let isSelected = selection != nil && selection?.id == selected?.id
        ZStack(alignment: .bottomTrailing) {
            if let selection {
                SelectableCell(selection: selection, selected: $selected) { texts }
                    .accessibilityLabel(entry.accessibilityText)
                    .accessibilityIdentifier("collection-cell-\(key)")
            } else {
                texts
                    .allowsHitTesting(false)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(entry.accessibilityText)
                    .accessibilityIdentifier("collection-cell-\(key)")
            }
            control
        }
        .padding(.vertical, Theme.tableRowSpacing)
        .background {
            if isSelected {
                RoundedRectangle(cornerRadius: Theme.pictureRadius).fill(Theme.selectedRow)
                    .padding(.horizontal, -Theme.tableRowSpacing)
            }
        }
        .overlay(alignment: .bottom) { Theme.rule.frame(height: 1).accessibilityHidden(true) }
    }

    private var control: some View {
        let library = model.library, game = model.gameID, count = entry.row.count
        return CountControl(count: count, label: "\(entry.name), \(entry.row.finish)", prefix: "collection-cell", key: key,
                            font: Theme.panelFont) {
            library.addCopies($0 - count, game: game, key: entry.id, name: entry.product?.name ?? entry.row.name)
        }
        .disabled(!library.canChange(game: game))
    }

    private var texts: some View {
        let isLarge = typeSize.isAccessibilitySize
        return HStack(alignment: .top, spacing: Theme.deckRowGap) {
            CardImage(product: entry.product, size: .row)
                .frame(width: Theme.listPictureHeight * PictureSize.row.aspectRatio, height: Theme.listPictureHeight)
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: Theme.deckRowGap) {
                    Text(entry.name)
                        .font(Theme.panelFont)
                        .foregroundStyle(Theme.body)
                        .lineLimit(isLarge ? 2 : 1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if !isLarge { price }
                }
                Text(facts)
                    .font(Theme.panelLineFont)
                    .foregroundStyle(Theme.muted)
                    .lineLimit(2)
                    .padding(.trailing, isLarge ? 0 : Theme.cellMinWidth + Theme.deckRowGap)
                if isLarge { price }
            }
            // The control's place: under the texts at the largest sizes, else right of the second line.
            .padding(.bottom, isLarge ? CountControl.height : 0)
        }
        .frame(maxWidth: .infinity, minHeight: Theme.listRowHeight, alignment: .topLeading)
        .contentShape([.interaction, .accessibility], Rectangle())
    }

    private var price: some View {
        Text(CardFacts.priceText(entry.price))
            .font(Theme.panelFont)
            .foregroundStyle(Theme.muted)
            .monospacedDigit()
            .lineLimit(1)
            .fixedSize()
    }

    /// `BLB · 21 · Foil`; no word for Normal, as in the gallery.
    private var facts: String {
        [entry.setText, entry.product?.number ?? "", entry.row.finish.caseInsensitiveCompare("Normal") == .orderedSame ? "" : entry.row.finish]
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }
}
#endif
