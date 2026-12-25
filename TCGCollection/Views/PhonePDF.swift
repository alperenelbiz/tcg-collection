#if os(iOS)
import SwiftUI

extension View {
    /// The iPhone's `pdfSaving` (the Mac's is in `ListScreen.swift`).
    func pdfSaving(_ export: PDFExport, model: AppModel) -> some View {
        modifier(PDFSharing(export: export, model: model))
    }
}

/// Where the iPhone's share sheet takes a made PDF from: `<temporary>/pdf-share/<file name>`, the folder emptied first
/// (one shared PDF at a time; the system copies what it sends). Pure but for the file system. iOS only: the Mac saves
/// through the save panel.
nonisolated enum PDFShareFile {
    static func write(_ made: PDFMade, in temporary: URL = FileManager.default.temporaryDirectory) throws -> URL {
        let folder = temporary.appending(path: "pdf-share", directoryHint: .isDirectory)
        try? FileManager.default.removeItem(at: folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appending(path: made.fileName)
        try made.data.write(to: file, options: .atomic)
        return file
    }
}

/// The iPhone's save step of a list's PDF (A51): a made PDF is written to `PDFShareFile` and the system's share sheet
/// (`UIActivityViewController`, the sheet `ShareLink` opens) offers it; the export's progress and cancel are the Mac's.
/// A failure of the write or of the chosen activity is said in the status line, as a failed save on the Mac; a cancel is
/// not. The stack going away drops a PDF not yet shared (`PDFExport.leave`).
private struct PDFSharing: ViewModifier {
    let export: PDFExport
    let model: AppModel
    @State private var shared: SharedFile?

    func body(content: Content) -> some View {
        content
            .onChange(of: export.made, initial: true) { _, made in
                guard let made, shared == nil else { return }
                do {
                    let file = SharedFile(url: try PDFShareFile.write(made))
                    model.afterCardSheet(.made) { shared = file }
                } catch {
                    export.made = nil
                    model.pdfSaveEnded(.failure(error))
                }
            }
            .coversUndo(shared != nil)
            .sheet(item: $shared, onDismiss: { export.made = nil }) { file in
                ActivitySheet(url: file.url) { error in
                    shared = nil
                    if let error { model.pdfSaveEnded(.failure(error)) }
                }
                .presentationDetents([.medium, .large])
                .ignoresSafeArea()
            }
            .onDisappear {
                if let notice = export.leave() { model.pdfEnded(notice) }
            }
    }
}

struct SharedFile: Identifiable {
    let url: URL
    var id: URL { url }
}

/// The system's share sheet on one file.
struct ActivitySheet: UIViewControllerRepresentable {
    let url: URL
    /// Called once the sheet ends: with the activity's error, nil for a share done or cancelled.
    let ended: ((any Error)?) -> Void
    /// Called before `ended` when something was done with the file, not for a cancel.
    var done: () -> Void = {}

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        controller.completionWithItemsHandler = { _, completed, _, error in
            if completed { done() }
            ended(error)
        }
        return controller
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
#endif
