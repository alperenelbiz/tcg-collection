import SwiftUI
import UniformTypeIdentifiers

/// The picture of an export, or how far it is.
struct ImageExportPreview: View {
    let export: ImageExport
    let prices: Bool
    @Environment(AppModel.self) private var model

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: Theme.controlRadius).fill(Theme.field)
            if let made = export.made {
                Image(decorative: made.preview, scale: 1)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                    .padding(Theme.textBoxPadding)
                    .accessibilityElement()
                    .accessibilityLabel("The image")
                    .accessibilityIdentifier("image-export-preview")
            } else {
                Text(export.failed ? "The image could not be made." : "Making the image… \(export.progress.done) / \(export.progress.total)")
                    .font(Theme.panelFont)
                    .monospacedDigit()
                    .foregroundStyle(Theme.muted)
                    .accessibilityIdentifier("image-export-note")
            }
        }
        .task(id: prices) { await export.make(prices: prices, from: model.pictures) }
    }
}

/// What can be done with the picture: the Mac copies or saves it, the iPhone shares it (its sheet also copies and saves).
/// `finished` is told once one of them was done.
struct ImageExportButtons: View {
    let export: ImageExport
    let prices: Bool
    var finished: () -> Void = {}
    @State private var failure: String?
    #if os(macOS)
    @State private var copied = false
    @State private var saving: PNGFile?
    #else
    @State private var shared: SharedFile?
    #endif

    var body: some View {
        let png = export.png(prices: prices)
        Group {
            if let failure {
                Text(failure).font(Theme.panelLineFont).foregroundStyle(Theme.riskText).accessibilityIdentifier("image-export-failure")
            }
            #if os(macOS)
            Button(copied ? "Copied" : "Copy") {
                guard let png else { return }
                Pasteboard.write(png: png)
                copied = true
                finished()
            }
            .accessibilityIdentifier("image-export-copy")
            Button("Save…") { saving = png.map { PNGFile(data: $0) } }
                .accessibilityIdentifier("image-export-save")
                .fileExporter(isPresented: Binding(get: { saving != nil }, set: { if !$0 { saving = nil } }), document: saving,
                              contentType: .png, defaultFilename: export.job.fileName) { result in
                    saving = nil
                    failure = PDFExport.saveNotice(result)?.replacingOccurrences(of: "The PDF", with: "The image")
                    if case .success = result { finished() }
                }
            #else
            Button("Share…") {
                guard let png else { return }
                do { shared = SharedFile(url: try PDFShareFile.write(PDFMade(data: png, fileName: export.job.fileName))) }
                catch { failure = "The image could not be shared: \(error.localizedDescription)" }
            }
            .accessibilityIdentifier("image-export-share")
            .sheet(item: $shared) { file in
                ActivitySheet(url: file.url, ended: { error in
                    shared = nil
                    if let error { failure = "The image could not be shared: \(error.localizedDescription)" }
                }, done: finished)
                .presentationDetents([.medium, .large])
                .ignoresSafeArea()
            }
            #endif
        }
        .buttonStyle(.sheet)
        .disabled(png == nil)
        #if os(macOS)
        .task(id: copied) {
            guard copied, (try? await Task.sleep(for: .seconds(2))) != nil else { return }
            copied = false
        }
        #endif
    }
}

/// The picked cards as one picture, before it leaves the app. "Back" returns to the picking; once the picture was copied, saved
/// or shared the button is "Done" and picking ends with it.
struct ImageExportSheet: View {
    let export: ImageExport
    /// Closes the sheet and ends the picking.
    let end: () -> Void
    @State private var prices = true
    @State private var isDone = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.sheetSpacing) {
            Text("Export Image")
                .font(Theme.panelTitleFont)
                .foregroundStyle(Theme.text)
            ImageExportPreview(export: export, prices: prices)
                #if os(macOS)
                .frame(height: 400)
                #endif
            if export.job.hasPrices {
                Toggle("Prices", isOn: $prices)
                    .font(Theme.panelFont)
                    .foregroundStyle(Theme.body)
                    #if os(iOS)
                    .tint(Theme.faint)
                    #endif
                    .accessibilityIdentifier("image-export-prices")
            }
            SheetButtons {
                Button(isDone ? "Done" : "Back") { if isDone { end() } else { dismiss() } }
                    .buttonStyle(.sheet)
                    .keyboardShortcut(.cancelAction)
                    .accessibilityIdentifier("image-export-close")
                SheetSpacer()
                ImageExportButtons(export: export, prices: prices) { isDone = true }
            }
        }
        .padding(Theme.sheetPadding)
        #if os(macOS)
        .frame(width: 600)
        #else
        .presentationDetents([.large])
        .tint(Theme.text)
        #endif
        .presentationBackground(Theme.surface)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("image-export-sheet")
    }
}

/// The picture as the save panel's document. Never opened by the app.
nonisolated struct PNGFile: FileDocument {
    static var readableContentTypes: [UTType] { [.png] }
    let data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        self.data = data
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}
