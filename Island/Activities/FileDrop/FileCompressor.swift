import Foundation
import AppKit
import AVFoundation
import PDFKit
import UniformTypeIdentifiers

/// What a set of files can be compressed into.
enum CompressionOption: String, CaseIterable, Identifiable {

    case zip, smallerImage, smallerVideo, smallerPDF

    var id: String { rawValue }

    var title: String {
        switch self {
        case .zip: return "Zip"
        case .smallerImage: return "Smaller images"
        case .smallerVideo: return "Smaller video"
        case .smallerPDF: return "Smaller PDF"
        }
    }

    var symbol: String {
        switch self {
        case .zip: return "doc.zipper"
        case .smallerImage: return "photo"
        case .smallerVideo: return "film"
        case .smallerPDF: return "doc.richtext"
        }
    }
}

/// Compresses with the system's own tools: `ditto` for zip archives, ImageIO,
/// AVFoundation and PDFKit for shrinking. Nothing leaves the Mac, and the
/// originals are kept.
enum FileCompressor {

    static func options(for urls: [URL]) -> [CompressionOption] {

        guard !urls.isEmpty else { return [] }

        var found: [CompressionOption] = [.zip]

        let kinds = urls.map { FileKind(url: $0) }

        if kinds.allSatisfy({ $0 == .image }) { found.append(.smallerImage) }
        if kinds.allSatisfy({ $0 == .video }) { found.append(.smallerVideo) }
        if kinds.allSatisfy({ $0 == .pdf }) { found.append(.smallerPDF) }

        return found
    }

    /// Compresses; returns the files it made.
    static func compress(
        _ files: [(source: URL, name: String, home: URL)],
        using option: CompressionOption
    ) async -> [URL] {

        switch option {

        case .zip:
            if let zip = await zip(files) { return [zip] }
            return []

        case .smallerImage:
            var results: [URL] = []
            for file in files {
                let ext = file.source.pathExtension.lowercased() == "png" ? "png" : "jpg"
                let output = OutputLocation.uniqueURL(base: file.name + " (smaller)", ext: ext, near: file.home)
                if let url = await Task.detached(priority: .userInitiated, operation: { shrinkImage(file.source, output) }).value {
                    results.append(url)
                }
            }
            return results

        case .smallerVideo:
            var results: [URL] = []
            for file in files {
                let output = OutputLocation.uniqueURL(base: file.name + " (smaller)", ext: "mp4", near: file.home)
                if let url = await FileConverter.export(file.source, output, preset: AVAssetExportPreset1280x720, type: .mp4) {
                    results.append(url)
                }
            }
            return results

        case .smallerPDF:
            var results: [URL] = []
            for file in files {
                let output = OutputLocation.uniqueURL(base: file.name + " (smaller)", ext: "pdf", near: file.home)
                if let url = await Task.detached(priority: .userInitiated, operation: { shrinkPDF(file.source, output) }).value {
                    results.append(url)
                }
            }
            return results
        }
    }

    // MARK: - Zip

    private static func zip(_ files: [(source: URL, name: String, home: URL)]) async -> URL? {

        guard let first = files.first else { return nil }

        let base = files.count == 1 ? first.name : "Archive"
        let output = OutputLocation.uniqueURL(base: base, ext: "zip", near: first.home)

        return await Task.detached(priority: .userInitiated) { () -> URL? in

            let fileManager = FileManager.default

            // Stage the files under their readable names, so the archive
            // doesn't carry the shelf's internal ones.
            let staging = fileManager.temporaryDirectory.appendingPathComponent("zip-" + UUID().uuidString, isDirectory: true)

            do {
                try fileManager.createDirectory(at: staging, withIntermediateDirectories: true)

                for file in files {
                    let target = staging.appendingPathComponent(file.name)
                    try fileManager.copyItem(at: file.source, to: target)
                }
            } catch {
                return nil
            }

            defer { try? fileManager.removeItem(at: staging) }

            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
            process.arguments = ["-c", "-k", "--sequesterRsrc", "--keepParent"]
                + (files.count == 1
                    ? [staging.appendingPathComponent(first.name).path]
                    : [staging.path])
                + [output.path]

            do {
                try process.run()
                process.waitUntilExit()
            } catch {
                return nil
            }

            return process.terminationStatus == 0 ? output : nil

        }.value
    }

    // MARK: - Images and PDFs

    /// Re-saves an image at a lower quality and at most 2048 px on its
    /// long side.
    private static func shrinkImage(_ url: URL, _ output: URL) -> URL? {

        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }

        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 2048
        ]

        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }

        let isPNG = output.pathExtension.lowercased() == "png"
        let type: UTType = isPNG ? .png : .jpeg

        guard let destination = CGImageDestinationCreateWithURL(output as CFURL, type.identifier as CFString, 1, nil) else {
            return nil
        }

        let final = isPNG ? image : (FileConverter.flatten(image) ?? image)

        CGImageDestinationAddImage(
            destination,
            final,
            [kCGImageDestinationLossyCompressionQuality: 0.6] as CFDictionary
        )

        return CGImageDestinationFinalize(destination) ? output : nil
    }

    /// Re-writes a PDF with its images as JPEG, sized for the screen.
    private static func shrinkPDF(_ url: URL, _ output: URL) -> URL? {

        guard let document = PDFDocument(url: url) else { return nil }

        let options: [PDFDocumentWriteOption: Any] = [
            .saveImagesAsJPEGOption: true,
            .optimizeImagesForScreenOption: true
        ]

        return document.write(to: output, withOptions: options) ? output : nil
    }
}
