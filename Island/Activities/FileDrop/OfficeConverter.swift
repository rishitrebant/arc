import Foundation
import AppKit
import PDFKit
import UniformTypeIdentifiers

/// Presentations and spreadsheets. macOS can't read these itself, but Apple's
/// own Keynote and Numbers can — so when they're installed ARC asks them to
/// do the export, locally. (PDF and images to PowerPoint need no app: ARC
/// writes the .pptx itself.)
enum OfficeBridge {

    static let keynoteID = "com.apple.Keynote"
    static let numbersID = "com.apple.Numbers"

    static func isInstalled(_ bundleID: String) -> Bool {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) != nil
    }

    static var keynoteInstalled: Bool { isInstalled(keynoteID) }
    static var numbersInstalled: Bool { isInstalled(numbersID) }

    /// Opens `input` in Keynote or Numbers and exports it as `target`.
    static func export(_ input: URL, _ output: URL, as target: ConversionTarget, kind: FileKind) async -> URL? {

        let app: String
        let format: String

        switch (kind, target) {
        case (.presentation, .pdf): app = "Keynote"; format = "PDF"
        case (.presentation, .pptx): app = "Keynote"; format = "Microsoft PowerPoint"
        case (.spreadsheet, .pdf): app = "Numbers"; format = "PDF"
        case (.spreadsheet, .xlsx): app = "Numbers"; format = "Microsoft Excel"
        case (.spreadsheet, .csv): app = "Numbers"; format = "CSV"
        default: return nil
        }

        let script = """
        with timeout of 600 seconds
            tell application "\(app)"
                set theDoc to open POSIX file "\(escape(input.path))"
                export theDoc to POSIX file "\(escape(output.path))" as \(format)
                close theDoc saving no
            end tell
        end timeout
        """

        guard case .success = await AppleScriptRunner.run(script) else { return nil }

        // CSV from Numbers lands as a folder when there are several sheets.
        return FileManager.default.fileExists(atPath: output.path) ? output : nil
    }

    private static func escape(_ path: String) -> String {
        path.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
    }
}

/// Writes a PowerPoint (.pptx) file: one slide per PDF page or image, each
/// picture filling the slide. A .pptx is a zip of XML parts, so this needs
/// nothing but `ditto`.
enum PPTXWriter {

    private static let slideWidth = 12_192_000    // 16:9, in EMU
    private static let slideHeight = 6_858_000

    /// `pages` are PNG-encoded slides, with their pixel sizes.
    static func write(pages: [(png: Data, width: Int, height: Int)], to output: URL) -> URL? {

        guard !pages.isEmpty else { return nil }

        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("pptx-" + UUID().uuidString, isDirectory: true)

        defer { try? fm.removeItem(at: root) }

        func put(_ path: String, _ text: String) throws {
            let url = root.appendingPathComponent(path)
            try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try text.write(to: url, atomically: true, encoding: .utf8)
        }

        do {
            try put("[Content_Types].xml", contentTypes(slides: pages.count))
            try put("_rels/.rels", rels([("rId1", "officeDocument", "ppt/presentation.xml")]))
            try put("ppt/presentation.xml", presentation(slides: pages.count))
            try put("ppt/_rels/presentation.xml.rels", presentationRels(slides: pages.count))
            try put("ppt/slideMasters/slideMaster1.xml", slideMaster)
            try put("ppt/slideMasters/_rels/slideMaster1.xml.rels", rels([
                ("rId1", "slideLayout", "../slideLayouts/slideLayout1.xml"),
                ("rId2", "theme", "../theme/theme1.xml")
            ]))
            try put("ppt/slideLayouts/slideLayout1.xml", slideLayout)
            try put("ppt/slideLayouts/_rels/slideLayout1.xml.rels", rels([
                ("rId1", "slideMaster", "../slideMasters/slideMaster1.xml")
            ]))
            try put("ppt/theme/theme1.xml", theme)

            for (index, page) in pages.enumerated() {

                let number = index + 1

                try put("ppt/slides/slide\(number).xml", slide(width: page.width, height: page.height))
                try put("ppt/slides/_rels/slide\(number).xml.rels", rels([
                    ("rId1", "slideLayout", "../slideLayouts/slideLayout1.xml"),
                    ("rId2", "image", "../media/image\(number).png")
                ]))

                let image = root.appendingPathComponent("ppt/media/image\(number).png")
                try fm.createDirectory(at: image.deletingLastPathComponent(), withIntermediateDirectories: true)
                try page.png.write(to: image)
            }
        } catch {
            return nil
        }

        try? fm.removeItem(at: output)

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        process.arguments = ["-c", "-k", "--norsrc", root.path, output.path]

        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            return nil
        }

        return process.terminationStatus == 0 ? output : nil
    }

    /// Every page of a PDF as a slide.
    static func write(pdf url: URL, to output: URL) -> URL? {

        guard let document = PDFDocument(url: url) else { return nil }

        var pages: [(png: Data, width: Int, height: Int)] = []

        for index in 0..<document.pageCount {

            guard let page = document.page(at: index) else { continue }

            let bounds = page.bounds(for: .mediaBox)
            let scale: CGFloat = 2
            let size = CGSize(width: bounds.width * scale, height: bounds.height * scale)

            let image = page.thumbnail(of: size, for: .mediaBox)

            guard
                let tiff = image.tiffRepresentation,
                let rep = NSBitmapImageRep(data: tiff),
                let png = rep.representation(using: .png, properties: [:])
            else { continue }

            pages.append((png, Int(size.width), Int(size.height)))
        }

        return write(pages: pages, to: output)
    }

    /// One image as a one-slide presentation.
    static func write(image url: URL, to output: URL) -> URL? {

        guard
            let image = NSImage(contentsOf: url),
            let tiff = image.tiffRepresentation,
            let rep = NSBitmapImageRep(data: tiff),
            let png = rep.representation(using: .png, properties: [:])
        else { return nil }

        return write(pages: [(png, rep.pixelsWide, rep.pixelsHigh)], to: output)
    }

    // MARK: - XML parts

    private static let ns = """
    xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" \
    xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" \
    xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main"
    """

    private static let header = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n"

    private static func contentTypes(slides: Int) -> String {

        var xml = header + """
        <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
        <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
        <Default Extension="xml" ContentType="application/xml"/>
        <Default Extension="png" ContentType="image/png"/>
        <Override PartName="/ppt/presentation.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.presentation.main+xml"/>
        <Override PartName="/ppt/slideMasters/slideMaster1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slideMaster+xml"/>
        <Override PartName="/ppt/slideLayouts/slideLayout1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slideLayout+xml"/>
        <Override PartName="/ppt/theme/theme1.xml" ContentType="application/vnd.openxmlformats-officedocument.theme+xml"/>

        """

        for number in 1...slides {
            xml += "<Override PartName=\"/ppt/slides/slide\(number).xml\" ContentType=\"application/vnd.openxmlformats-officedocument.presentationml.slide+xml\"/>\n"
        }

        return xml + "</Types>"
    }

    private static func rels(_ items: [(String, String, String)]) -> String {

        var xml = header + "<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\">\n"

        for (id, type, target) in items {
            xml += "<Relationship Id=\"\(id)\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/\(type)\" Target=\"\(target)\"/>\n"
        }

        return xml + "</Relationships>"
    }

    private static func presentation(slides: Int) -> String {

        var ids = ""
        for number in 1...slides {
            ids += "<p:sldId id=\"\(255 + number)\" r:id=\"rId\(number + 2)\"/>"
        }

        return header + """
        <p:presentation \(ns)>
        <p:sldMasterIdLst><p:sldMasterId id="2147483648" r:id="rId1"/></p:sldMasterIdLst>
        <p:sldIdLst>\(ids)</p:sldIdLst>
        <p:sldSz cx="\(slideWidth)" cy="\(slideHeight)"/>
        <p:notesSz cx="6858000" cy="9144000"/>
        </p:presentation>
        """
    }

    private static func presentationRels(slides: Int) -> String {

        var items: [(String, String, String)] = [
            ("rId1", "slideMaster", "slideMasters/slideMaster1.xml"),
            ("rId2", "theme", "theme/theme1.xml")
        ]

        for number in 1...slides {
            items.append(("rId\(number + 2)", "slide", "slides/slide\(number).xml"))
        }

        return rels(items)
    }

    private static var slideMaster: String {
        header + """
        <p:sldMaster \(ns)>
        <p:cSld><p:bg><p:bgRef idx="1001"><a:schemeClr val="bg1"/></p:bgRef></p:bg>
        <p:spTree><p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr><p:grpSpPr/></p:spTree></p:cSld>
        <p:clrMap bg1="lt1" tx1="dk1" bg2="lt2" tx2="dk2" accent1="accent1" accent2="accent2" accent3="accent3" accent4="accent4" accent5="accent5" accent6="accent6" hlink="hlink" folHlink="folHlink"/>
        <p:sldLayoutIdLst><p:sldLayoutId id="2147483649" r:id="rId1"/></p:sldLayoutIdLst>
        </p:sldMaster>
        """
    }

    private static var slideLayout: String {
        header + """
        <p:sldLayout \(ns) type="blank" preserve="1">
        <p:cSld name="Blank"><p:spTree><p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr><p:grpSpPr/></p:spTree></p:cSld>
        <p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr>
        </p:sldLayout>
        """
    }

    private static func slide(width: Int, height: Int) -> String {

        // Fit the picture inside the slide, centred.
        let scale = min(Double(slideWidth) / Double(width), Double(slideHeight) / Double(height))
        let w = Int(Double(width) * scale)
        let h = Int(Double(height) * scale)
        let x = (slideWidth - w) / 2
        let y = (slideHeight - h) / 2

        return header + """
        <p:sld \(ns)>
        <p:cSld><p:spTree>
        <p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr><p:grpSpPr/>
        <p:pic>
        <p:nvPicPr><p:cNvPr id="2" name="Picture 1"/><p:cNvPicPr><a:picLocks noChangeAspect="1"/></p:cNvPicPr><p:nvPr/></p:nvPicPr>
        <p:blipFill><a:blip r:embed="rId2"/><a:stretch><a:fillRect/></a:stretch></p:blipFill>
        <p:spPr><a:xfrm><a:off x="\(x)" y="\(y)"/><a:ext cx="\(w)" cy="\(h)"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom></p:spPr>
        </p:pic>
        </p:spTree></p:cSld>
        <p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr>
        </p:sld>
        """
    }

    private static var theme: String {
        header + """
        <a:theme xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" name="ARC">
        <a:themeElements>
        <a:clrScheme name="ARC">
        <a:dk1><a:srgbClr val="000000"/></a:dk1><a:lt1><a:srgbClr val="FFFFFF"/></a:lt1>
        <a:dk2><a:srgbClr val="1F1F1F"/></a:dk2><a:lt2><a:srgbClr val="EEEEEE"/></a:lt2>
        <a:accent1><a:srgbClr val="0A84FF"/></a:accent1><a:accent2><a:srgbClr val="30D158"/></a:accent2>
        <a:accent3><a:srgbClr val="FF9F0A"/></a:accent3><a:accent4><a:srgbClr val="FF453A"/></a:accent4>
        <a:accent5><a:srgbClr val="BF5AF2"/></a:accent5><a:accent6><a:srgbClr val="64D2FF"/></a:accent6>
        <a:hlink><a:srgbClr val="0A84FF"/></a:hlink><a:folHlink><a:srgbClr val="BF5AF2"/></a:folHlink>
        </a:clrScheme>
        <a:fontScheme name="ARC">
        <a:majorFont><a:latin typeface="Helvetica Neue"/><a:ea typeface=""/><a:cs typeface=""/></a:majorFont>
        <a:minorFont><a:latin typeface="Helvetica Neue"/><a:ea typeface=""/><a:cs typeface=""/></a:minorFont>
        </a:fontScheme>
        <a:fmtScheme name="ARC">
        <a:fillStyleLst><a:solidFill><a:schemeClr val="phClr"/></a:solidFill><a:solidFill><a:schemeClr val="phClr"/></a:solidFill><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:fillStyleLst>
        <a:lnStyleLst><a:ln w="6350"><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:ln><a:ln w="12700"><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:ln><a:ln w="19050"><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:ln></a:lnStyleLst>
        <a:effectStyleLst><a:effectStyle><a:effectLst/></a:effectStyle><a:effectStyle><a:effectLst/></a:effectStyle><a:effectStyle><a:effectLst/></a:effectStyle></a:effectStyleLst>
        <a:bgFillStyleLst><a:solidFill><a:schemeClr val="phClr"/></a:solidFill><a:solidFill><a:schemeClr val="phClr"/></a:solidFill><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:bgFillStyleLst>
        </a:fmtScheme>
        </a:themeElements>
        </a:theme>
        """
    }
}
