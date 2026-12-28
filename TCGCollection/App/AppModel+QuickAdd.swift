import SwiftUI

/// The tabs of the Mac's inspector.
enum InspectorTab { case card, quickAdd }

/// Opening and closing Quick Add; its session is `QuickAddModel`. The stored properties are in `AppModel.swift`.
extension AppModel {
    func makeQuickAdd() -> QuickAddModel {
        QuickAddModel(library: library, prices: prices, reader: reader, defaults: defaults,
                      settled: { [unowned self] in catalogSettled(game: $0) }, version: { [unowned self] in catalogVersion },
                      setsWithCards: { [unowned self] game in
                          // Only an index that is kept up to date: a scan still to come may bring a set, and without the
                          // collector role none comes.
                          guard GameSections.showsSets(profile(of: game)), !setIndexInWork(game) else { return nil }
                          return setIndexes[game].map { Set($0.sets.keys) }
                      })
    }

    /// The Mac: the inspector's tab, beside the list on show; where none has an inspector (a card's page, the Sets list) on
    /// the Collection. The iPhone: the sheet. Not while a sheet or a dialog is open, as `undo`: leaving the screen would take
    /// the dialog away.
    func openQuickAdd() {
        guard !showsSheet, !dialogIsOpen() else { return }
        #if os(macOS)
        inspectorTab = .quickAdd
        inspectorOpen = true
        if inspectorsShown.isEmpty || !pagesShown.isEmpty { showRoot(of: .collection) }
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
