import CoreGraphics
import Foundation
import ImageIO
import Observation

/// The picture of one export, made while its sheet is open: the cards' pictures are read once (`PictureStore`), and it is drawn
/// again when "Prices" changes. The sheet going away ends it.
@Observable
final class ImageExport: Identifiable {
    nonisolated struct Made: Equatable, Sendable {
        let png: Data
        /// The same, small enough to show.
        let preview: CGImage
        let prices: Bool
    }

    let job: ImageJob
    private(set) var made: Made?
    private(set) var failed = false
    /// The pictures had so far, of all.
    private(set) var progress: PDFProgress
    @ObservationIgnored private var pictures: [URL: Data]?

    init(_ job: ImageJob) {
        self.job = job
        progress = PDFProgress(done: 0, total: job.pictures.count)
    }

    /// The picture to copy, save or share: only the one with the prices as chosen now.
    func png(prices: Bool) -> Data? { made.flatMap { $0.prices == prices || !job.hasPrices ? $0.png : nil } }

    func make(prices: Bool, from store: PictureStore) async {
        guard png(prices: prices) == nil else { return }
        failed = false
        if pictures == nil {
            var done = 0
            let all = job.pictures
            let found = await PDFExport.collect(all, pictures: store) { _ in
                done += 1
                progress = PDFProgress(done: done, total: all.count)
            }
            guard !Task.isCancelled else { return }
            pictures = found
        }
        let new = await Self.draw(job.subject, prices: prices, pictures: pictures ?? [:])
        guard !Task.isCancelled else { return }
        if let new { made = new } else { failed = true }
    }

    @concurrent private nonisolated static func draw(_ subject: ImageJob.Subject, prices: Bool, pictures: [URL: Data]) async -> Made? {
        guard let png = ExportImage.data(subject, prices: prices, pictures: pictures),
              let source = CGImageSourceCreateWithData(png as CFData, nil),
              let preview = CGImageSourceCreateThumbnailAtIndex(source, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                                                            kCGImageSourceThumbnailMaxPixelSize: 1800] as CFDictionary)
        else { return nil }
        return Made(png: png, preview: preview, prices: prices)
    }
}
