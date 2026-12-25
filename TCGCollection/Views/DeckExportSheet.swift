import SwiftUI

/// What the export sheet shows, taken when "Export…" is clicked.
struct DeckExportContent: Identifiable {
    let id = UUID()
    let deckName: String
    let text: String
    /// The deck as a picture; nil without cards, or while its cards are still being read.
    var image: ImageJob?
}

/// A80: "Export <deck>": the deck as a picture (`ImageExport`) or as Paste… text (`DeckExport.text`), read-only and selectable, with Copy and Done.
/// An empty deck says so and its Copy is off. It shows the text taken when it opened (`DeckExportContent`).
struct DeckExportSheet: View {
    let deckName: String
    let text: String
    @State private var copy: DeckExportCopy
    @Environment(\.dismiss) private var dismiss

    @State private var showsImage = false
    @State private var export: ImageExport?

    init(deckName: String, text: String, image: ImageJob? = nil, copy: DeckExportCopy = DeckExportCopy(write: Pasteboard.write)) {
        self.deckName = deckName
        self.text = text
        _export = State(initialValue: image.map { ImageExport($0) })
        _copy = State(initialValue: copy)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.sheetSpacing) {
            Text("Export \(deckName)")
                .font(Theme.panelTitleFont)
                .foregroundStyle(Theme.text)
                .accessibilityIdentifier("deck-export-title")
            if let export {
                Picker("Format", selection: $showsImage) {
                    Text("Text").tag(false)
                    Text("Image").tag(true)
                }
                .pickerStyle(.segmented)
                .tint(Theme.faint)
                .labelsHidden()
                .accessibilityIdentifier("deck-export-format")
                if showsImage {
                    ImageExportPreview(export: export, prices: false)
                        #if os(macOS)
                        .frame(height: 420)
                        #endif
                }
            }
            if !showsImage {
            ScrollView {
                Text(text.isEmpty ? "This deck has no cards." : text)
                    .font(Theme.panelFont)
                    .foregroundStyle(text.isEmpty ? Theme.muted : Theme.text)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(Theme.textBoxPadding)
                    .accessibilityIdentifier("deck-export-text")
            }
            .textBox()
            #if os(macOS)
            .frame(minHeight: 240, maxHeight: 420)
            #endif
            }
            SheetButtons {
                if showsImage, let export {
                    ImageExportButtons(export: export, prices: false)
                } else {
                    Button(copy.copied ? "Copied" : "Copy") { copy.copy(text) }
                        .buttonStyle(.sheet)
                        .disabled(text.isEmpty)
                        .accessibilityIdentifier("deck-export-copy")
                }
                SheetSpacer()
                Button("Done") { dismiss() }
                    .sheetDefaultButton()
                    .accessibilityIdentifier("deck-export-done")
                    .onEscape { dismiss() }
            }
        }
        .padding(Theme.sheetPadding)
        #if os(macOS)
        .frame(width: Theme.settingsWidth)
        #else
        .presentationDetents([.large])
        .tint(Theme.text)
        #endif
        .presentationBackground(Theme.surface)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("deck-export-sheet")
        .task(id: copy.copied) {
            guard copy.copied else { return }
            try? await Task.sleep(for: .seconds(2))
            copy.copied = false
        }
    }
}
