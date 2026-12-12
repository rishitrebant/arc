import Foundation
import AppKit
import AVFoundation
import PDFKit
import UniformTypeIdentifiers
import CoreText

/// A format a file can be converted to.
enum ConversionTarget: String, CaseIterable, Identifiable {

    // Images
    case jpeg, png, heic, tiff, gif, bmp
    // Documents
    case pdf, txt, rtf, docx, html
    // Presentations and spreadsheets
    case pptx, xlsx, csv
    // Audio
    case m4a, wav, aiff, caf
    // Video
    case mp4, mov, m4v

    var id: String { rawValue }

    var title: String {
        switch self {
        case .jpeg: return "JPEG"
        case .png: return "PNG"
        case .heic: return "HEIC"
        case .tiff: return "TIFF"
        case .gif: return "GIF"
        case .bmp: return "BMP"
        case .pdf: return "PDF"
        case .txt: return "Plain text"
        case .rtf: return "Rich text"
        case .docx: return "Word"
        case .html: return "HTML"
        case .pptx: return "PowerPoint"
        case .xlsx: return "Excel"
        case .csv: return "CSV"
        case .m4a: return "M4A"
        case .wav: return "WAV"
        case .aiff: return "AIFF"
        case .caf: return "CAF"
        case .mp4: return "MP4"
        case .mov: return "MOV"
        case .m4v: return "M4V"
        }
    }

    var fileExtension: String {
        switch self {
        case .jpeg: return "jpg"
        case .tiff: return "tiff"
        case .docx: return "docx"
        default: return rawValue
        }
    }

    var symbol: String {
        switch self {
        case .jpeg, .png, .heic, .tiff, .gif, .bmp: return "photo"
        case .pdf: return "doc.richtext"
        case .txt, .rtf, .docx, .html, .csv: return "doc.text"
        case .pptx: return "rectangle.on.rectangle"
        case .xlsx: return "tablecells"
        case .m4a, .wav, .aiff, .caf: return "waveform"
        case .mp4, .mov, .m4v: return "film"
        }
    }
}

/// What a file is, as far as conversion cares.
enum FileKind {

    case image, pdf, text, presentation, spreadsheet, video, audio, other

    init(url: URL) {

        let ext = url.pathExtension.lowercased()

        if ["pptx", "ppt", "pps", "ppsx", "key", "odp"].contains(ext) {
            self = .presentation
            return
        }

        if ["xlsx", "xls", "numbers", "csv", "ods"].contains(ext) {
            self = .spreadsheet
            return
        }

        // Word-processor and web documents that macOS can open as text.
        if ["doc", "docx", "odt", "rtf", "rtfd", "html", "htm", "txt", "md", "markdown", "webarchive"].contains(ext) {
            self = .text
            return
        }

        guard let type = UTType(filenameExtension: ext) else {
            self = .other
            return
        }

        if type.conforms(to: .pdf) { self = .pdf }
        else if type.conforms(to: .image) { self = .image }
        else if type.conforms(to: .movie) || type.conforms(to: .video) { self = .video }
        else if type.conforms(to: .audio) { self = .audio }
        else if type.conforms(to: .text) || type.conforms(to: .rtf) || type.conforms(to: .html) { self = .text }
        else { self = .other }
    }
}

/// Converts files between common formats with the system's own frameworks
/// (ImageIO, PDFKit, AVFoundation, AppKit's document readers) — nothing
/// leaves the Mac. Results are new files next to the original; the
/// originals are untouched.
enum FileConverter {

    /// What a set of files can become: the formats every one of them can
    /// reach (for several files) — never the format a file already is.
    static func targets(for urls: [URL]) -> [ConversionTarget] {

        guard !urls.isEmpty else { return [] }

        let perFile = urls.map { Set(targets(forOne: $0)) }

        var common = perFile[0]
        for set in perFile.dropFirst() { common.formIntersection(set) }

        return ConversionTarget.allCases.filter(common.contains)
    }

    /// A short description of what a file is, for the drop panel.
    static func kindDescription(of url: URL) -> String {
        switch FileKind(url: url) {
        case .image: return "Image"
        case .pdf: return "PDF"
        case .text: return "Document"
        case .presentation: return "Presentation"
        case .spreadsheet: return "Spreadsheet"
        case .video: return "Video"
        case .audio: return "Audio"
        case .other: return "File"
        }
    }

    private static func targets(forOne url: URL) -> [ConversionTarget] {

        let ext = url.pathExtension.lowercased()

        var found: [ConversionTarget]

        switch FileKind(url: url) {

        case .image:
            found = [.jpeg, .png, .heic, .tiff, .gif, .bmp, .pdf, .pptx]

        case .pdf:
            found = [.png, .jpeg, .txt, .pptx]

        case .presentation:
            // Keynote does the reading; without it there's nothing to offer.
            found = OfficeBridge.keynoteInstalled
                ? (ext == "key" ? [.pdf, .pptx] : [.pdf])
                : []

        case .spreadsheet:
            if OfficeBridge.numbersInstalled {
                found = [.pdf]
                if ext != "xlsx" { found.append(.xlsx) }
                if ext != "csv" { found.append(.csv) }
            } else {
                found = []
            }

        case .text:
            found = [.pdf, .txt, .rtf, .docx, .html]

        case .video:
            found = [.mp4, .mov, .m4v, .m4a, .gif]

        case .audio:
            found = [.m4a, .wav, .aiff, .caf]

        case .other:
            found = []
        }

        // Not the format it already is.
        let own: ConversionTarget? = {
            switch ext {
            case "jpg", "jpeg": return .jpeg
            case "tif", "tiff": return .tiff
            case "text": return .txt
            case "htm": return .html
            default: return ConversionTarget(rawValue: ext)
            }
        }()

        if let own { found.removeAll { $0 == own } }

        return found
    }

    /// Converts every file that can become `target`; the rest are skipped.
    /// Each result lands in the folder returned by `destination(for:)`.
    static func convert(
        _ files: [(source: URL, name: String, home: URL)],
        to target: ConversionTarget
    ) async -> [URL] {

        var results: [URL] = []

        for file in files {

            let output = OutputLocation.uniqueURL(
                base: file.name,
                ext: target.fileExtension,
                near: file.home
            )

            if let converted = await convert(file.source, to: target, output: output) {
                results.append(converted)
            }
        }

        return results
    }

    private static func convert(_ url: URL, to target: ConversionTarget, output: URL) async -> URL? {

        let kind = FileKind(url: url)

        switch (kind, target) {

        case (.image, .jpeg), (.image, .png), (.image, .heic), (.image, .tiff), (.image, .gif), (.image, .bmp):
            return await detached { imageToImage(url, output, target) }

        case (.image, .pdf):
            return await detached { imageToPDF(url, output) }

        case (.pdf, .png), (.pdf, .jpeg):
            return await detached { pdfToImage(url, output, target) }

        case (.pdf, .txt):
            return await detached { pdfToText(url, output) }

        case (.pdf, .pptx):
            return await detached { PPTXWriter.write(pdf: url, to: output) }

        case (.image, .pptx):
            return await detached { PPTXWriter.write(image: url, to: output) }

        case (.presentation, .pdf), (.presentation, .pptx), (.spreadsheet, .pdf), (.spreadsheet, .xlsx), (.spreadsheet, .csv):
            return await OfficeBridge.export(url, output, as: target, kind: kind)

        case (.text, .pdf):
            return await detached { textToPDF(url, output) }

        case (.text, .txt), (.text, .rtf), (.text, .docx), (.text, .html):
            return await detached { textToDocument(url, output, target) }

        case (.video, .mp4):
            return await export(url, output, preset: AVAssetExportPresetHighestQuality, type: .mp4)

        case (.video, .mov):
            return await export(url, output, preset: AVAssetExportPresetHighestQuality, type: .mov)

        case (.video, .m4v):
            return await export(url, output, preset: AVAssetExportPresetHighestQuality, type: .m4v)

        case (.video, .m4a), (.audio, .m4a):
            return await export(url, output, preset: AVAssetExportPresetAppleM4A, type: .m4a)

        case (.video, .gif):
            return await videoToGIF(url, output)

        case (.audio, .wav), (.audio, .aiff), (.audio, .caf):
            return await detached { audioToPCM(url, output) }

        default:
            return nil
        }
    }

    private static func detached(_ work: @escaping @Sendable () -> URL?) async -> URL? {
        await Task.detached(priority: .userInitiated, operation: work).value
    }

    // MARK: - Images

    private static func imageToImage(_ url: URL, _ output: URL, _ target: ConversionTarget) -> URL? {

        guard
            let source = CGImageSourceCreateWithURL(url as CFURL, nil),
            let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else {
            return nil
        }

        let type: UTType
        switch target {
        case .png: type = .png
        case .heic: type = .heic
        case .tiff: type = .tiff
        case .gif: type = .gif
        case .bmp: type = .bmp
        default: type = .jpeg
        }

        guard let destination = CGImageDestinationCreateWithURL(output as CFURL, type.identifier as CFString, 1, nil) else {
            return nil
        }

        // JPEG and BMP can't hold transparency: flatten onto white.
        let flattened = (target == .jpeg || target == .bmp) ? flatten(image) ?? image : image

        CGImageDestinationAddImage(
            destination,
            flattened,
            [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary
        )

        return CGImageDestinationFinalize(destination) ? output : nil
    }

    static func flatten(_ image: CGImage) -> CGImage? {

        guard let context = CGContext(
            data: nil,
            width: image.width,
            height: image.height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else {
            return nil
        }

        let rect = CGRect(x: 0, y: 0, width: image.width, height: image.height)

        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(rect)
        context.draw(image, in: rect)

        return context.makeImage()
    }

    private static func imageToPDF(_ url: URL, _ output: URL) -> URL? {

        guard let image = NSImage(contentsOf: url), let page = PDFPage(image: image) else {
            return nil
        }

        let document = PDFDocument()
        document.insert(page, at: 0)

        return document.write(to: output) ? output : nil
    }

    // MARK: - PDF

    private static func pdfToImage(_ url: URL, _ output: URL, _ target: ConversionTarget) -> URL? {

        guard
            let document = PDFDocument(url: url),
            let page = document.page(at: 0)
        else {
            return nil
        }

        let bounds = page.bounds(for: .mediaBox)
        let scale: CGFloat = 2

        let image = page.thumbnail(
            of: CGSize(width: bounds.width * scale, height: bounds.height * scale),
            for: .mediaBox
        )

        guard
            let tiff = image.tiffRepresentation,
            let rep = NSBitmapImageRep(data: tiff),
            let data = rep.representation(
                using: target == .png ? .png : .jpeg,
                properties: target == .png ? [:] : [.compressionFactor: 0.9]
            )
        else {
            return nil
        }

        do {
            try data.write(to: output)
            return output
        } catch {
            return nil
        }
    }

    /// The text of the PDF, page after page.
    private static func pdfToText(_ url: URL, _ output: URL) -> URL? {

        guard let text = PDFDocument(url: url)?.string, !text.isEmpty else { return nil }

        do {
            try text.write(to: output, atomically: true, encoding: .utf8)
            return output
        } catch {
            return nil
        }
    }

    // MARK: - Documents

    /// Text and word-processor documents to another document format.
    private static func textToDocument(_ url: URL, _ output: URL, _ target: ConversionTarget) -> URL? {

        let text: NSAttributedString

        if let attributed = Self.loadDocument(url) {
            text = attributed
        } else if let plain = try? String(contentsOf: url, encoding: .utf8) {
            text = NSAttributedString(string: plain, attributes: [.font: NSFont.systemFont(ofSize: 12)])
        } else {
            return nil
        }

        let type: NSAttributedString.DocumentType
        switch target {
        case .rtf: type = .rtf
        case .docx: type = .officeOpenXML
        case .html: type = .html
        default: type = .plain
        }

        let range = NSRange(location: 0, length: text.length)

        guard let data = try? text.data(from: range, documentAttributes: [.documentType: type]) else {
            return nil
        }

        do {
            try data.write(to: output)
            return output
        } catch {
            return nil
        }
    }

    /// Paginated US Letter PDF with a margin.
    private static func textToPDF(_ url: URL, _ output: URL) -> URL? {

        let text: NSAttributedString

        if let attributed = Self.loadDocument(url) {
            text = attributed
        } else if let plain = try? String(contentsOf: url, encoding: .utf8) {
            text = NSAttributedString(
                string: plain,
                attributes: [.font: NSFont.systemFont(ofSize: 12)]
            )
        } else {
            return nil
        }

        let page = CGRect(x: 0, y: 0, width: 612, height: 792)
        let margin: CGFloat = 54
        let body = page.insetBy(dx: margin, dy: margin)

        var mediaBox = page

        guard let context = CGContext(output as CFURL, mediaBox: &mediaBox, nil) else { return nil }

        let framesetter = CTFramesetterCreateWithAttributedString(text)
        var location = 0

        repeat {

            context.beginPDFPage(nil)

            let path = CGPath(rect: body, transform: nil)
            let frame = CTFramesetterCreateFrame(framesetter, CFRange(location: location, length: 0), path, nil)

            CTFrameDraw(frame, context)

            let visible = CTFrameGetVisibleStringRange(frame)

            context.endPDFPage()

            guard visible.length > 0 else { break }

            location += visible.length

        } while location < text.length

        context.closePDF()

        return output
    }

    /// Opens a document with whichever reader fits its extension (the
    /// automatic one doesn't always recognise Word files).
    private static func loadDocument(_ url: URL) -> NSAttributedString? {

        let types: [NSAttributedString.DocumentType]

        switch url.pathExtension.lowercased() {
        case "docx": types = [.officeOpenXML]
        case "doc": types = [.docFormat]
        case "odt": types = [.openDocument]
        case "rtf": types = [.rtf]
        case "rtfd": types = [.rtfd]
        case "html", "htm": types = [.html]
        case "webarchive": types = [.webArchive]
        default: types = []
        }

        for type in types {
            if let result = try? NSAttributedString(
                url: url,
                options: [.documentType: type],
                documentAttributes: nil
            ) {
                return result
            }
        }

        return try? NSAttributedString(url: url, options: [:], documentAttributes: nil)
    }

    // MARK: - Audio

    /// Audio to WAV, AIFF or CAF (the container follows the output's
    /// extension), as 16-bit PCM.
    private static func audioToPCM(_ url: URL, _ output: URL) -> URL? {

        guard let input = try? AVAudioFile(forReading: url) else { return nil }

        let format = input.processingFormat

        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: format.sampleRate,
            AVNumberOfChannelsKey: format.channelCount,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: output.pathExtension.lowercased() == "aiff"
        ]

        guard let file = try? AVAudioFile(
            forWriting: output,
            settings: settings,
            commonFormat: format.commonFormat,
            interleaved: format.isInterleaved
        ) else {
            return nil
        }

        let capacity: AVAudioFrameCount = 32_768

        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity) else { return nil }

        do {
            while input.framePosition < input.length {
                try input.read(into: buffer, frameCount: capacity)
                guard buffer.frameLength > 0 else { break }
                try file.write(from: buffer)
            }
            return output
        } catch {
            return nil
        }
    }

    // MARK: - Audio / video export

    static func export(
        _ url: URL,
        _ output: URL,
        preset: String,
        type: AVFileType
    ) async -> URL? {

        let asset = AVURLAsset(url: url)

        guard let session = AVAssetExportSession(asset: asset, presetName: preset) else { return nil }

        session.outputURL = output
        session.outputFileType = type

        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            session.exportAsynchronously { continuation.resume() }
        }

        return session.status == .completed ? output : nil
    }

    /// A short animated GIF of the video (first 10 s, 12 fps, 480 wide).
    private static func videoToGIF(_ url: URL, _ output: URL) async -> URL? {

        let asset = AVURLAsset(url: url)

        guard let duration = try? await asset.load(.duration) else { return nil }

        let seconds = min(10, max(0.1, duration.seconds))
        let fps = 12.0
        let count = max(1, Int(seconds * fps))

        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 480, height: 480)
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero

        guard let destination = CGImageDestinationCreateWithURL(
            output as CFURL, UTType.gif.identifier as CFString, count, nil
        ) else {
            return nil
        }

        CGImageDestinationSetProperties(
            destination,
            [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary
        )

        let frameProperties = [
            kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 1.0 / fps]
        ] as CFDictionary

        var added = 0

        for index in 0..<count {

            let time = CMTime(seconds: Double(index) / fps, preferredTimescale: 600)

            if let frame = try? await generator.image(at: time).image {
                CGImageDestinationAddImage(destination, frame, frameProperties)
                added += 1
            }
        }

        guard added > 0, CGImageDestinationFinalize(destination) else { return nil }

        return output
    }
}

/// Where converted and compressed files go: in the folder the original came
/// from (the Downloads folder if that isn't somewhere we can write, such as
/// the shelf's own temporary copies).
enum OutputLocation {

    static func folder(forOriginal original: URL) -> URL {

        let dir = original.deletingLastPathComponent()

        let temp = FileManager.default.temporaryDirectory.path
        let inTemp = dir.path.hasPrefix(temp) || dir.path.hasPrefix("/private" + temp) || dir.path.hasPrefix("/var/folders")

        if !inTemp, FileManager.default.isWritableFile(atPath: dir.path) {
            return dir
        }

        return FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first ?? dir
    }

    /// `name.ext`, or `name 2.ext`, `name 3.ext`… if that's taken.
    static func uniqueURL(base: String, ext: String, near home: URL) -> URL {

        let stem = (base as NSString).deletingPathExtension
        var candidate = home.appendingPathComponent("\(stem).\(ext)")
        var number = 2

        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = home.appendingPathComponent("\(stem) \(number).\(ext)")
            number += 1
        }

        return candidate
    }
}
