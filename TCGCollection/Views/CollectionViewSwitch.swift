import SwiftUI

/// The Collection's view in its toolbar: on the Mac both views side by side, on the iPhone a button to the other one.
struct CollectionViewSwitch: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        #if os(macOS)
        Picker("View", selection: Bindable(model).collectionViewMode) {
            Label("Gallery", systemImage: "square.grid.2x2")
                .help("Gallery")
                .accessibilityIdentifier("collection-view-gallery")
                .tag(CollectionViewMode.gallery)
            Label("Table", systemImage: "list.bullet")
                .help("Table")
                .accessibilityIdentifier("collection-view-table")
                .tag(CollectionViewMode.rows)
        }
        .pickerStyle(.segmented)
        .labelStyle(.iconOnly)
        .tint(Theme.faint)
        .accessibilityIdentifier("collection-view")
        #else
        let isList = model.collectionViewMode == .rows
        Button(isList ? "Show as gallery" : "Show as list", systemImage: isList ? "square.grid.2x2" : "list.bullet") {
            model.collectionViewMode = isList ? .gallery : .rows
        }
        .accessibilityIdentifier("collection-view")
        #endif
    }
}

#if os(macOS)
/// View › the Collection's view.
struct CollectionViewCommand: View {
    let model: AppModel?

    var body: some View {
        Button(model?.collectionViewMode == .rows ? "Show Collection as Gallery" : "Show Collection as Table") {
            if let model { model.collectionViewMode = model.collectionViewMode == .rows ? .gallery : .rows }
        }
        .disabled(model == nil)
    }
}
#endif
