import SwiftUI

/// The texts of a list's tools.
enum ToolText {
    /// After the choice a menu shows: without it the words do not look like something to press. In the text itself, so it
    /// stands on its line and grows with it.
    static var chevron: Text {
        Text(" \(Image(systemName: "chevron.down"))").font(Theme.toolChevronFont).foregroundStyle(Theme.faint)
    }

    /// A set's name can be longer than the page has room for; the menu and VoiceOver have all of it.
    static func short(_ text: String) -> String { text.count > 20 ? text.prefix(19).trimmingCharacters(in: .whitespaces) + "…" : text }
}
