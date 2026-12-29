import CoreImage
import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// The PNG of a deck or of picked cards, in the app's dark look. Drawn with Core Graphics and Core Text, the same on the Mac and
/// the iPhone. Pure: no clock, no network, no file. Places are in points from the top left; `scale` pixels to a point.
nonisolated enum ExportImage {
    static let scale: CGFloat = 2.5
    /// A long list gets fewer pixels to a point: programs refuse pictures taller than this.
    static let mostPixels: CGFloat = 16_000
    static let margin: CGFloat = 28

    static func data(_ subject: ImageJob.Subject, prices: Bool, pictures: [URL: Data]) -> Data? {
        switch subject {
        case .deck(let deck): draw(deck, pictures: pictures)
        case .cards(let image): draw(image, prices: prices, pictures: pictures)
        }
    }

    // MARK: A deck

    /// Inside the margins: ten cards of a deck of a hundred, eight of a deck of thirty different ones.
    static let deckWidth: CGFloat = 810
    static let bandHeight: CGFloat = 124
    /// The art's part of the band's width, at its right.
    private static let coverPart: CGFloat = 0.62
    private static let deckTop: CGFloat = bandHeight + 22

    struct DeckTile: Equatable, Sendable {
        let line: DeckLine
        let frame: CGRect
    }

    struct DeckLayout: Equatable, Sendable {
        let size: CGSize
        let headings: [(heading: DeckHeading, origin: CGPoint, width: CGFloat)]
        let tiles: [DeckTile]

        static func == (a: DeckLayout, b: DeckLayout) -> Bool {
            a.size == b.size && a.tiles == b.tiles && a.headings.map(\.heading) == b.headings.map(\.heading)
        }
    }

    /// The gallery's grid (`DeckGrid`), every heading and card at its place.
    static func layout(_ deck: DeckImage) -> DeckLayout {
        let grid = DeckGrid.layout(deck.headings, width: deckWidth, shape: (Games.game(deck.gameID) ?? Games.all[0]).cardShape)
        var y = deckTop, headings: [(heading: DeckHeading, origin: CGPoint, width: CGFloat)] = [], tiles: [DeckTile] = []
        for band in grid.bands {
            var bottom = y
            for part in band {
                headings.append((part.heading, CGPoint(x: margin + part.x, y: y), part.width))
                var top = y + Theme.deckGalleryHeading
                for row in part.rows {
                    var x = margin + part.x, height: CGFloat = 0
                    for line in part.heading.lines[row] {
                        let size = grid.size(of: line)
                        tiles.append(DeckTile(line: line, frame: CGRect(origin: CGPoint(x: x, y: top), size: size)))
                        x += size.width + Theme.deckTileGap
                        height = max(height, size.height)
                    }
                    top += height + Theme.deckGalleryGap
                }
                bottom = max(bottom, top)
            }
            y = bottom + 4
        }
        return DeckLayout(size: CGSize(width: deckWidth + 2 * margin, height: y - Theme.deckGalleryGap - 4 + margin), headings: headings, tiles: tiles)
    }

    private static func draw(_ deck: DeckImage, pictures: [URL: Data]) -> Data? {
        let layout = layout(deck)
        guard let canvas = Canvas(layout.size) else { return nil }
        if let data = deck.cover.flatMap({ pictures[$0] }), let picture = canvas.image(data, points: 1000).map(DeckCover.sharpened) {
            // On whole pixels: a band that begins inside one leaves a line there.
            let left = (layout.size.width * (1 - coverPart) / 2).rounded() * 2
            let band = CGRect(x: left, y: 0, width: layout.size.width - left, height: bandHeight)
            let sharp = DeckCover.sharpWidth(game: deck.gameID, picture: CGSize(width: picture.width, height: picture.height), band: band.size,
                                             displayScale: canvas.scale)
            let place = CGRect(x: band.maxX - sharp, y: 0, width: sharp, height: band.height)
            if sharp < band.width, let ground = mirrored(picture, art: place.size, band: band.size, game: deck.gameID) {
                canvas.art(ground, card: CGRect(origin: .zero, size: band.size), band: band, isFaded: false)
            }
            canvas.art(picture, card: DeckCover.card(game: deck.gameID, band: place.size), band: place, isFaded: sharp < band.width)
            canvas.shade(band)
        }
        let inner = layout.size.width - 2 * margin
        canvas.text([(deck.name, .text)], font: .init(size: 34, isBold: true), x: margin, top: bandHeight - 74, width: inner * 0.8)
        let count = deck.cards
        canvas.text([(deck.format + "   ", .muted), ("\(count)", .bold), (count == 1 ? " card" : " cards", .muted)],
                    font: .init(size: 15), x: margin, top: bandHeight - 30, width: inner)
        for (heading, origin, width) in layout.headings {
            canvas.text([(heading.name, .bold), (" \(heading.count)", .muted)], font: .init(size: 13), x: origin.x, top: origin.y, width: width)
        }
        for tile in layout.tiles {
            guard !Task.isCancelled else { return nil }
            let line = tile.line, isTurned = DeckGrid.isTurned(line)
            let picture = deck.pictures[line.id].flatMap { pictures[$0] }.flatMap { canvas.image($0, points: max(tile.frame.width, tile.frame.height)) }
            canvas.card(picture, name: line.name, in: tile.frame, radius: Theme.deckCardRadius(width: min(tile.frame.width, tile.frame.height)),
                        turned: isTurned && (picture.map { $0.height > $0.width } ?? false))
            if line.card.count > 1 { canvas.count(line.card.count, in: tile.frame, size: 11) }
        }
        return canvas.png()
    }

    /// The ground beside the art: the art going on to the left, every second time mirrored, blurred as one.
    private static func mirrored(_ picture: CGImage, art: CGSize, band: CGSize, game: String) -> CGImage? {
        guard let canvas = Canvas(band) else { return nil }
        for index in 0..<DeckCover.mirrors(art: art.width, band: band.width) {
            let place = CGRect(origin: CGPoint(x: band.width - art.width * CGFloat(index + 1), y: 0), size: art)
            canvas.art(picture, card: DeckCover.card(game: game, band: art), band: place, isFaded: false, isMirrored: !index.isMultiple(of: 2))
        }
        return canvas.context.makeImage().flatMap { canvas.blurred($0, radius: 24) }
    }

    // MARK: Picked cards

    static let cellGap: CGFloat = 16
    private static let cellTextHeight: CGFloat = 42

    struct CardsLayout: Equatable, Sendable {
        let size: CGSize
        /// Of each card's picture.
        let frames: [CGRect]
        /// The title's line has no room for the facts beside it.
        let stacksFacts: Bool
    }

    static func columns(cards: Int) -> Int {
        switch cards {
        case ..<4: max(cards, 1)
        case 4: 2
        case ...12: 3
        case ...30: 5
        default: 8
        }
    }

    static func layout(_ image: CardsImage, prices: Bool) -> CardsLayout {
        let columns = columns(cards: image.cards.count), width: CGFloat = columns == 1 ? 300 : columns <= 3 ? 190 : 150
        let height = (width * 88 / 63).rounded(), inner = CGFloat(columns) * (width + cellGap) - cellGap
        let title = Canvas.width([(image.title, .text)], font: .init(size: 26, isBold: true))
        let stacks = title + 20 + Canvas.width(facts(image, prices: prices), font: .init(size: 14)) > inner
        let top = margin + 32 + (stacks ? 22 : 0) + 14
        let frames = image.cards.indices.map { index in
            CGRect(x: margin + CGFloat(index % columns) * (width + cellGap),
                   y: top + CGFloat(index / columns) * (height + cellTextHeight + cellGap), width: width, height: height)
        }
        return CardsLayout(size: CGSize(width: inner + 2 * margin, height: (frames.last?.maxY ?? top) + cellTextHeight + margin - 6),
                           frames: frames, stacksFacts: stacks)
    }

    private static func facts(_ image: CardsImage, prices: Bool) -> [(String, Canvas.Tone)] {
        let facts = image.facts(prices: prices)
        return [("\(facts.cards)", .bold), (facts.cards == 1 ? " card" : " cards", .muted)] + (facts.sum.map { [("   " + $0, .bold)] } ?? [])
            + (facts.note.map { [((facts.sum == nil ? "   " : " ") + $0, .muted)] } ?? [])
    }

    private static func draw(_ image: CardsImage, prices: Bool, pictures: [URL: Data]) -> Data? {
        let layout = layout(image, prices: prices)
        guard let canvas = Canvas(layout.size) else { return nil }
        let inner = layout.size.width - 2 * margin, facts = facts(image, prices: prices)
        canvas.text([(image.title, .text)], font: .init(size: 26, isBold: true), x: margin, top: margin, width: inner)
        if layout.stacksFacts {
            canvas.text(facts, font: .init(size: 14), x: margin, top: margin + 34, width: inner)
        } else {
            let width = Canvas.width(facts, font: .init(size: 14))
            canvas.text(facts, font: .init(size: 14), x: margin + inner - width, top: margin + 11, width: width + 1)
        }
        for (card, frame) in zip(image.cards, layout.frames) {
            guard !Task.isCancelled else { return nil }
            canvas.card(card.picture.flatMap { pictures[$0] }.flatMap { canvas.image($0, points: frame.height) }, name: card.name, in: frame,
                        radius: Theme.deckCardRadius(width: frame.width), turned: false)
            if card.count > 1 { canvas.count(card.count, in: frame, size: 15) }
            canvas.text([(card.name, .bold)], font: .init(size: 13), x: frame.minX, top: frame.maxY + 7, width: frame.width)
            let price: [(String, Canvas.Tone)] = !prices ? []
                : [(CardFacts.priceText(card.price), card.price == nil ? .muted : .bold)]
                    + (card.count > 1 && card.price != nil ? [(" each", .muted)] : [])
            let width = Canvas.width(price, font: .init(size: 12))
            canvas.text(price, font: .init(size: 12), x: frame.maxX - width, top: frame.maxY + 25, width: width + 1)
            canvas.text([(card.detail, .muted)], font: .init(size: 12), x: frame.minX, top: frame.maxY + 25, width: frame.width - width - 8)
        }
        return canvas.png()
    }

    // MARK: Drawing

    /// A dark page of `size` points, drawn on from its top left.
    struct Canvas {
        enum Tone { case text, bold, muted }

        struct Face {
            var size: CGFloat
            var isBold = false
        }

        let context: CGContext
        let size: CGSize
        let scale: CGFloat

        init?(_ size: CGSize) {
            let scale = min(ExportImage.scale, ExportImage.mostPixels / max(size.height, size.width))
            guard let space = CGColorSpace(name: CGColorSpace.sRGB),
                  let context = CGContext(data: nil, width: Int((size.width * scale).rounded()), height: Int((size.height * scale).rounded()),
                                          bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
            else { return nil }
            self.context = context
            self.size = size
            self.scale = scale
            context.interpolationQuality = .high
            context.setFillColor(Self.color("#1B1B1C"))
            context.fill(CGRect(x: 0, y: 0, width: context.width, height: context.height))
            // From here on places are points from the top left.
            context.translateBy(x: 0, y: CGFloat(context.height))
            context.scaleBy(x: scale, y: -scale)
        }

        static func color(_ hex: String, alpha: Double = 1) -> CGColor {
            let (red, green, blue) = Theme.rgb(hex: hex) ?? (0, 0, 0)
            return CGColor(srgbRed: red, green: green, blue: blue, alpha: alpha)
        }

        /// The picture made small enough for a side of `points`; nil for bytes that are no picture.
        func image(_ data: Data, points: CGFloat) -> CGImage? {
            guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
            return CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: Int((points * scale).rounded(.up)),
            ] as CFDictionary)
        }

        /// The picture filling `frame`; `turned`: lying on its right side. Without one a grey card with its name.
        func card(_ picture: CGImage?, name: String, in frame: CGRect, radius: CGFloat, turned: Bool) {
            context.saveGState()
            context.addPath(CGPath(roundedRect: frame, cornerWidth: radius, cornerHeight: radius, transform: nil))
            context.clip()
            if let picture {
                context.translateBy(x: frame.midX, y: frame.midY)
                context.scaleBy(x: 1, y: -1)
                if turned { context.rotate(by: -.pi / 2) }
                let box = turned ? CGSize(width: frame.height, height: frame.width) : frame.size
                let fill = max(box.width / CGFloat(picture.width), box.height / CGFloat(picture.height))
                let drawn = CGSize(width: CGFloat(picture.width) * fill, height: CGFloat(picture.height) * fill)
                context.draw(picture, in: CGRect(x: -drawn.width / 2, y: -drawn.height / 2, width: drawn.width, height: drawn.height))
                context.restoreGState()
            } else {
                context.setFillColor(Self.color("#3A3A3D"))
                context.fill(frame)
                context.restoreGState()
                text([(name, .text)], font: Face(size: frame.width < 100 ? 9 : 13), x: frame.minX + 6, top: frame.minY + 6, width: frame.width - 12)
            }
        }

        /// The picture without its details; `radius` in points.
        func blurred(_ picture: CGImage, radius: CGFloat) -> CGImage? {
            let source = CIImage(cgImage: picture)
            return CIContext().createCGImage(source.clampedToExtent().applyingGaussianBlur(sigma: Double(radius * scale)), from: source.extent)
        }

        /// The art of a card in `band`; `card`: the whole card's frame there. `isFaded`: its left runs out over what lies there.
        func art(_ picture: CGImage, card: CGRect, band: CGRect, isFaded: Bool, isMirrored: Bool = false) {
            context.saveGState()
            context.clip(to: band)
            context.beginTransparencyLayer(auxiliaryInfo: nil)
            defer {
                context.endTransparencyLayer()
                context.restoreGState()
            }
            context.saveGState()
            if isMirrored {
                context.translateBy(x: 2 * band.midX, y: 0)
                context.scaleBy(x: -1, y: 1)
            }
            let place = card.offsetBy(dx: band.minX, dy: band.minY)
            context.translateBy(x: place.minX, y: place.maxY)
            context.scaleBy(x: 1, y: -1)
            context.draw(picture, in: CGRect(origin: .zero, size: place.size))
            context.restoreGState()
            if isFaded, let space = CGColorSpace(name: CGColorSpace.sRGB),
               let fade = CGGradient(colorsSpace: space, colors: DeckCover.fade.map { Self.color("#000000", alpha: $0.shows) } as CFArray,
                                     locations: DeckCover.fade.map { CGFloat($0.at) }) {
                context.setBlendMode(.destinationIn)
                context.drawLinearGradient(fade, start: CGPoint(x: band.minX, y: 0), end: CGPoint(x: band.maxX, y: 0), options: [.drawsAfterEndLocation])
            }
        }

        /// The band's left fades into the ground, where the name stands.
        func shade(_ band: CGRect) {
            context.saveGState()
            context.clip(to: band)
            if let space = CGColorSpace(name: CGColorSpace.sRGB),
               let fade = CGGradient(colorsSpace: space, colors: [Self.color("#1B1B1C"), Self.color("#1B1B1C", alpha: 0.1)] as CFArray, locations: [0, 0.7]) {
                context.drawLinearGradient(fade, start: CGPoint(x: band.minX + 2, y: 0), end: CGPoint(x: band.maxX, y: 0), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
            }
            context.restoreGState()
        }

        /// "×3" in a white box at the lower right of a card.
        func count(_ count: Int, in frame: CGRect, size: CGFloat) {
            let text = line([("×\(count)", .bold)], font: Face(size: size, isBold: true), ink: Self.color("#111112"))
            let width = CGFloat(CTLineGetTypographicBounds(text, nil, nil, nil)), inset = frame.width * 0.045
            let box = CGRect(x: frame.maxX - inset - width - size, y: frame.maxY - inset - size * 1.6, width: width + size, height: size * 1.6)
            context.setFillColor(Self.color("#FFFFFF"))
            context.addPath(CGPath(roundedRect: box, cornerWidth: size * 0.36, cornerHeight: size * 0.36, transform: nil))
            context.fillPath()
            draw(text, x: box.minX + size / 2, baseline: box.midY + size * 0.36)
        }

        /// One line, cut with "…" at `width`.
        func text(_ parts: [(String, Tone)], font: Face, x: CGFloat, top: CGFloat, width: CGFloat) {
            guard !parts.isEmpty, width > 0 else { return }
            let whole = line(parts, font: font)
            var shown = whole
            if CGFloat(CTLineGetTypographicBounds(whole, nil, nil, nil)) > width {
                let dots = line([("…", parts[parts.count - 1].1)], font: font)
                guard let cut = CTLineCreateTruncatedLine(whole, Double(width), .end, dots) else { return }
                shown = cut
            }
            draw(shown, x: x, baseline: top + CTFontGetAscent(Self.font(font, .text)))
        }

        static func width(_ parts: [(String, Tone)], font: Face) -> CGFloat {
            CGFloat(CTLineGetTypographicBounds(line(parts, font: font, ink: nil), nil, nil, nil))
        }

        func png() -> Data? {
            let out = NSMutableData()
            guard let image = context.makeImage(),
                  let destination = CGImageDestinationCreateWithData(out as CFMutableData, UTType.png.identifier as CFString, 1, nil) else { return nil }
            CGImageDestinationAddImage(destination, image, nil)
            return CGImageDestinationFinalize(destination) ? out as Data : nil
        }

        private func draw(_ line: CTLine, x: CGFloat, baseline: CGFloat) {
            context.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
            context.textPosition = CGPoint(x: x, y: baseline)
            CTLineDraw(line, context)
        }

        private func line(_ parts: [(String, Tone)], font: Face, ink: CGColor? = nil) -> CTLine { Self.line(parts, font: font, ink: ink) }

        private static func line(_ parts: [(String, Tone)], font: Face, ink: CGColor?) -> CTLine {
            let text = NSMutableAttributedString()
            for (words, tone) in parts {
                text.append(NSAttributedString(string: words.split(whereSeparator: \.isNewline).joined(separator: " "), attributes: [
                    NSAttributedString.Key(kCTFontAttributeName as String): self.font(font, tone),
                    NSAttributedString.Key(kCTForegroundColorAttributeName as String): ink ?? color(tone == .muted ? "#A5A5A8" : "#FFFFFF"),
                ]))
            }
            return CTLineCreateWithAttributedString(text)
        }

        private static func font(_ face: Face, _ tone: Tone) -> CTFont {
            let isBold = face.isBold || tone == .bold
            return CTFontCreateUIFontForLanguage(isBold ? .emphasizedSystem : .system, face.size, nil)
                ?? CTFontCreateWithName((isBold ? "Helvetica-Bold" : "Helvetica") as CFString, face.size, nil)
        }
    }
}
