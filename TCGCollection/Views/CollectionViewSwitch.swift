#if os(macOS)
import SwiftUI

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
