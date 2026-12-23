/// How the Collection lays out its printings: the gallery, or rows (the Mac's table, the iPhone's list). Kept on this device
/// only, never in the user folder. The first time, the gallery.
nonisolated enum CollectionViewMode: String, Sendable, CaseIterable {
    case gallery, rows

    /// The preference's key.
    static let key = "collectionViewMode"

    /// The stored value; nil or a value this build does not know is the gallery.
    init(stored: String?) {
        self = stored.flatMap(Self.init(rawValue:)) ?? .gallery
    }
}
