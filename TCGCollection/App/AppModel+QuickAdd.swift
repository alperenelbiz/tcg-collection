import SwiftUI

/// The tabs of the Mac's inspector.
enum InspectorTab { case card, quickAdd }

/// Opening and closing Quick Add; its session is `QuickAddModel`. The stored properties are in `AppModel.swift`.
extension AppModel {
    func makeQuickAdd() -> QuickAddModel {
        QuickAddModel(library: library, prices: prices, reader: reader, defaults: defaults,
                      settled: { [unowned self] in catalogSettled(game: $0) }, version: { [unowned self] in catalogVersion },
                      setsWithCards: { [unowned self] game in
                          // A scan still to come may bring a set.
                          setIndexInWork(game) ? nil : setIndexes[game].map { Set($0.sets.keys) }
                      })
    }

    /// The Mac: the inspector's tab, beside the list on show; where none has an inspector (a card's page, the Sets list) on
    /// the Collection. The iPhone: the sheet.
    func openQuickAdd() {
        guard !showsSheet else { return }
        #if os(macOS)
        inspectorTab = .quickAdd
        inspectorOpen = true
        if inspectorsShown.isEmpty { showRoot(of: .collection) }
        quickAddAsked += 1
        #else
        afterCardSheet { self.showsQuickAdd = true }
        #endif
    }

    /// The inspector was hidden, or the iPhone's sheet has gone.
    func quickAddClosed() {
        #if os(iOS)
        // Its `onDismiss` and its content's `onDisappear` both say so.
        guard quickAddOnScreen else { return }
        quickAddOnScreen = false
        quickAdd.sayAdded()
        #endif
        quickAdd.close()
        inspectorTab = .card
        #if os(iOS)
        // What waited for a sheet to go.
        cardSheetClosed()
        #endif
    }
}
