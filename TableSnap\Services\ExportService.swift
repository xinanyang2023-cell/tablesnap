import Foundation
import UIKit
import CoreText

enum ExportFormat: String, CaseIterable, Identifiable {
    case xlsx
    case csv
    case markdown
    case txt
    case pdf

    var id: String { rawValue }

    var title: String {
        switch self {
        case .xlsx: return "Excel (.xlsx)"
        case .csv: return "CSV (.csv)"
        case .markdown: return "Markdown (.md)"
        case .txt: return "Plain Text (.txt)"
        case .pdf: return "PDF Document (.pdf)"
        }
    }

    var subtitle: String {
        switch self {
        case .xlsx: return String(localized: "export.xlsx.sub", defaultValue: "Native spreadsheet for Excel, Numbers & Sheets")
        case .csv: return String(localized: "export.csv.sub", defaultValue: "Universal UTF-8 comma-separated file")
        case .markdown: return String(localized: "export.md.sub", defaultValue: "Great for Notion, Obsidian & GitHub")
        case .txt: return String(localized: "export.txt.sub", defaultValue: "Clean unformatted text")
        case .pdf: return String(localized: "export.pdf.sub", defaultValue: "Ready to print or share")
        }
    }

    var systemImage: String {
        switch self {
        case .xlsx: return "tablecells.fill"
        case .csv: return "doc.plaintext"
        case .markdown: return "number.square"
        case .txt: return "doc.text"
        case .pdf: return "doc.richtext"
        }
    }

    var fileExtension: String { rawValue }
}

enum ExportService {
    // MARK: - Public Export Entrypoints

    static func exportFile(document: ScanDocument, format: ExportFormat) throws -> URL {
        let safeName = sanitizeFilename(document.title)
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(safeName).\(format.fileExtension)")

        switch format {
        case .xlsx:
            let data = xlsxData(from: document.grid, sheetName: document.title)
            try data.write(to: url, options: .atomic)
        case .csv:
            let csv = csvString(from: document.grid)
            // UTF-8 BOM ensures Excel opens accented/CJK characters cleanly
            let bom = "\u{FEFF}"
            try (bom + csv).write(to: url, atomically: true, encoding: .utf8)
        case .markdown:
            let md = document.mode == .table ? markdownTable(from: document.grid) : document.extractedText
            try md.write(to: url, atomically: true, encoding: .utf8)
        case .txt:
            let txt = document.mode == .table ? tsvString(from: document.grid) : document.extractedText
            try txt.write(to: url, atomically: true, encoding: .utf8)
        case .pdf:
            let data = pdfData(for: document)
            try data.write(to: url, options: .atomic)
        }
        return url
    }

    // MARK: - CSV / TSV / Markdown

    static func csvString(from grid: TableGrid) -> String {
        grid.normalizedRows.map { row in
            row.map { escapeCSVField($0) }.joined(separator: ",")
        }.joined(separator: "\r\n")
    }

    static func tsvString(from grid: TableGrid) -> String {
        grid.normalizedRows.map { row in
            row.map { $0.replacingOccurrences(of: "\t", with: " ").replacingOccurrences(of: "\n", with: " ") }
                .joined(separator: "\t")
        }.joined(separator: "\n")
    }

    static func markdownTable(from grid: TableGrid) -> String {
        let rows = grid.normalizedRows
        guard let first = rows.first else { return "" }
        let cols = first.count
        func formatRow(_ cells: [String]) -> String {
            "| " + cells.map { $0.replacingOccurrences(of: "|", with: "\\|").replacingOccurrences(of: "\n", with: " ") }.joined(separator: " | ") + " |"
        }
        var lines: [String] = []
        lines.append(formatRow(first))
        lines.append("| " + Array(repeating: "---", count: cols).joined(separator: " | ") + " |")
        for row in rows.dropFirst() {
            lines.append(formatRow(row))
        }
        return lines.joined(separator: "\n")
    }

    private static func escapeCSVField(_ field: String) -> String {
        let needsQuoting = field.contains(",") || field.contains("\"") || field.contains("\n") || field.contains("\r")
        if needsQuoting {
            return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return field
    }

    // MARK: - Native XLSX Generator (OpenXML + Minimal ZIP Store)

    static func xlsxData(from grid: TableGrid, sheetName: String) -> Data {
        let cleanSheetName = sanitizeSheetName(sheetName)
        let rows = grid.normalizedRows
        let colCount = grid.columnCount

        let contentTypes = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
          <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
          <Default Extension="xml" ContentType="application/xml"/>
          <Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>
          <Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>
          <Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>
        </Types>
        """

        let rootRels = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
          <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>
        </Relationships>
        """

        let workbook = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
          <sheets>
            <sheet name="\(xmlEscape(cleanSheetName))" sheetId="1" r:id="rId1"/>
          </sheets>
        </workbook>
        """

        let workbookRels = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
          <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>
          <Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>
        </Relationships>
        """

        // Style 0 = regular body, Style 1 = bold tinted header
        let styles = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
          <fonts count="2">
            <font><sz val="11"/><name val="Calibri"/></font>
            <font><b/><sz val="11"/><color rgb="FF0F766E"/><name val="Calibri"/></font>
          </fonts>
          <fills count="3">
            <fill><patternFill patternType="none"/></fill>
            <fill><patternFill patternType="gray125"/></fill>
            <fill><patternFill patternType="solid"><fgColor rgb="FFE6F4F1"/><bgColor indexed="64"/></patternFill></fill>
          </fills>
          <borders count="1">
            <border><left/><right/><top/><bottom/><diagonal/></border>
          </borders>
          <cellStyleXfs count="1">
            <xf numFmtId="0" fontId="0" fillId="0" borderId="0"/>
          </cellStyleXfs>
          <cellXfs count="2">
            <xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>
            <xf numFmtId="0" fontId="1" fillId="2" borderId="0" xfId="0" applyFont="1" applyFill="1"/>
          </cellXfs>
        </styleSheet>
        """

        var colsXML = "<cols>"
        for c in 0..<colCount {
            let maxLen = rows.map { c < $0.count ? $0[c].count : 0 }.max() ?? 10
            let width = min(max(Double(maxLen) + 4.0, 12.0), 42.0)
            colsXML += "<col min=\"\(c + 1)\" max=\"\(c + 1)\" width=\"\(String(format: "%.1f", width))\" customWidth=\"1\"/>"
        }
        colsXML += "</cols>"

        var rowsXML = ""
        for (rIdx, row) in rows.enumerated() {
            let excelRow = rIdx + 1
            let isHeader = grid.hasHeaderRow && rIdx == 0
            rowsXML += "<row r=\"\(excelRow)\">"
            for (cIdx, rawValue) in row.enumerated() {
                let ref = "\(TableGrid.columnLetter(cIdx))\(excelRow)"
                let styleAttr = isHeader ? " s=\"1\"" : " s=\"0\""
                let trimmed = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
                if !isHeader, let num = Double(trimmed), trimmed.first != "0" || trimmed == "0" || trimmed.hasPrefix("0.") {
                    rowsXML += "<c r=\"\(ref)\"\(styleAttr)><v>\(num)</v></c>"
                } else {
                    rowsXML += "<c r=\"\(ref)\"\(styleAttr) t=\"inlineStr\"><is><t>\(xmlEscape(rawValue))</t></is></c>"
                }
            }
            rowsXML += "</row>"
        }

        let sheetXML = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
          \(colsXML)
          <sheetData>\(rowsXML)</sheetData>
        </worksheet>
        """

        let entries: [(name: String, data: Data)] = [
            ("[Content_Types].xml", Data(contentTypes.utf8)),
            ("_rels/.rels", Data(rootRels.utf8)),
            ("xl/workbook.xml", Data(workbook.utf8)),
            ("xl/_rels/workbook.xml.rels", Data(workbookRels.utf8)),
            ("xl/styles.xml", Data(styles.utf8)),
            ("xl/worksheets/sheet1.xml", Data(sheetXML.utf8))
        ]
        return MinimalZipArchive.makeArchive(entries: entries)
    }

    // MARK: - PDF Generator (Styled Formal Report with Multi-Page Support)

    static func pdfData(for document: ScanDocument) -> Data {
        let pageBounds = CGRect(x: 0, y: 0, width: 612, height: 792) // US Letter
        let margin: CGFloat = 40
        let contentWidth = pageBounds.width - margin * 2
        let footerSpace: CGFloat = 32
        let maxY = pageBounds.height - margin - footerSpace

        let tealText = UIColor(red: 14/255, green: 122/255, blue: 112/255, alpha: 1)
        let tealHeaderBg = UIColor(red: 227/255, green: 242/255, blue: 240/255, alpha: 1)
        let zebraBg = UIColor(red: 247/255, green: 248/255, blue: 250/255, alpha: 1)
        let borderColor = UIColor(red: 218/255, green: 223/255, blue: 230/255, alpha: 1)
        let inkColor = UIColor(red: 15/255, green: 23/255, blue: 42/255, alpha: 1)
        let mutedColor = UIColor(red: 100/255, green: 116/255, blue: 139/255, alpha: 1)

        let dateFormatter = DateFormatter()
        dateFormatter.dateStyle = .medium
        dateFormatter.timeStyle = .short
        let dateStamp = dateFormatter.string(from: document.updatedAt)

        let renderer = UIGraphicsPDFRenderer(bounds: pageBounds)
        return renderer.pdfData { ctx in
            var pageNumber = 0

            func drawFooter() {
                let footerAttrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 9),
                    .foregroundColor: mutedColor
                ]
                let leftText = "Generated with TableSnap • \(dateStamp)"
                leftText.draw(in: CGRect(x: margin, y: pageBounds.height - margin - 14, width: contentWidth * 0.7, height: 14), withAttributes: footerAttrs)
                let pageLabel = "Page \(pageNumber)"
                let rightStyle = NSMutableParagraphStyle()
                rightStyle.alignment = .right
                let rightAttrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 9, weight: .medium),
                    .foregroundColor: mutedColor,
                    .paragraphStyle: rightStyle
                ]
                pageLabel.draw(in: CGRect(x: margin + contentWidth * 0.7, y: pageBounds.height - margin - 14, width: contentWidth * 0.3, height: 14), withAttributes: rightAttrs)
            }

            func beginNewPage(withTitle: Bool) -> CGFloat {
                ctx.beginPage()
                pageNumber += 1
                drawFooter()
                var y = margin
                if withTitle {
                    let titleAttrs: [NSAttributedString.Key: Any] = [
                        .font: UIFont.systemFont(ofSize: 20, weight: .bold),
                        .foregroundColor: inkColor
                    ]
                    document.title.draw(in: CGRect(x: margin, y: y, width: contentWidth, height: 28), withAttributes: titleAttrs)
                    y += 28

                    let subText = document.mode == .table
                        ? "\(document.grid.rowCount) rows × \(document.grid.columnCount) columns  •  \(dateStamp)"
                        : dateStamp
                    let subAttrs: [NSAttributedString.Key: Any] = [
                        .font: UIFont.systemFont(ofSize: 10),
                        .foregroundColor: mutedColor
                    ]
                    subText.draw(in: CGRect(x: margin, y: y, width: contentWidth, height: 16), withAttributes: subAttrs)
                    y += 24
                }
                return y
            }

            if document.mode == .table {
                let rows = document.grid.normalizedRows
                let colCount = max(document.grid.columnCount, 1)

                // Compute proportional column widths from max text length
                var weights: [CGFloat] = Array(repeating: 1, count: colCount)
                for c in 0..<colCount {
                    let maxChars = rows.map { c < $0.count ? min($0[c].count, 32) : 0 }.max() ?? 6
                    weights[c] = CGFloat(max(maxChars, 6))
                }
                let totalWeight = max(weights.reduce(0, +), 1)
                let colWidths = weights.map { contentWidth * ($0 / totalWeight) }

                let cellPaddingX: CGFloat = 6
                let cellPaddingY: CGFloat = 6

                func rowHeight(for cells: [String], isHeader: Bool) -> CGFloat {
                    let font = UIFont.systemFont(ofSize: isHeader ? 10 : 9.5, weight: isHeader ? .bold : .regular)
                    var tallest: CGFloat = 24
                    for c in 0..<colCount {
                        let text = c < cells.count ? cells[c] : ""
                        let availableW = max(colWidths[c] - cellPaddingX * 2, 16)
                        let rect = (text as NSString).boundingRect(
                            with: CGSize(width: availableW, height: 200),
                            options: [.usesLineFragmentOrigin, .usesFontLeading],
                            attributes: [.font: font],
                            context: nil
                        )
                        tallest = max(tallest, ceil(rect.height) + cellPaddingY * 2)
                    }
                    return tallest
                }

                func drawRow(_ cells: [String], at y: CGFloat, height: CGFloat, isHeader: Bool, isZebra: Bool) {
                    let cg = ctx.cgContext
                    let rowRect = CGRect(x: margin, y: y, width: contentWidth, height: height)

                    if isHeader {
                        cg.setFillColor(tealHeaderBg.cgColor)
                        cg.fill(rowRect)
                    } else if isZebra {
                        cg.setFillColor(zebraBg.cgColor)
                        cg.fill(rowRect)
                    }

                    cg.setStrokeColor(borderColor.cgColor)
                    cg.setLineWidth(0.6)
                    cg.stroke(rowRect)

                    var x = margin
                    for c in 0..<colCount {
                        let w = colWidths[c]
                        if c > 0 {
                            cg.move(to: CGPoint(x: x, y: y))
                            cg.addLine(to: CGPoint(x: x, y: y + height))
                            cg.strokePath()
                        }

                        let value = c < cells.count ? cells[c] : ""
                        let isNumeric = !isHeader && TableGrid.parseNumber(value) != nil
                        let style = NSMutableParagraphStyle()
                        style.alignment = isNumeric ? .right : .left
                        style.lineBreakMode = .byWordWrapping

                        let attrs: [NSAttributedString.Key: Any] = [
                            .font: UIFont.systemFont(ofSize: isHeader ? 10 : 9.5, weight: isHeader ? .bold : .regular),
                            .foregroundColor: isHeader ? tealText : inkColor,
                            .paragraphStyle: style
                        ]
                        let textRect = CGRect(x: x + cellPaddingX, y: y + cellPaddingY, width: max(w - cellPaddingX * 2, 12), height: height - cellPaddingY * 2)
                        (value as NSString).draw(in: textRect, withAttributes: attrs)
                        x += w
                    }
                }

                var y = beginNewPage(withTitle: true)
                let headerCells = document.grid.hasHeaderRow ? rows.first : nil

                for (rIdx, row) in rows.enumerated() {
                    let isHeader = document.grid.hasHeaderRow && rIdx == 0
                    let h = rowHeight(for: row, isHeader: isHeader)

                    if y + h > maxY {
                        y = beginNewPage(withTitle: false)
                        if let headerCells, !isHeader {
                            let hh = rowHeight(for: headerCells, isHeader: true)
                            drawRow(headerCells, at: y, height: hh, isHeader: true, isZebra: false)
                            y += hh
                        }
                    }

                    let zebraIndex = document.grid.hasHeaderRow ? (rIdx - 1) : rIdx
                    drawRow(row, at: y, height: h, isHeader: isHeader, isZebra: !isHeader && zebraIndex % 2 == 1)
                    y += h
                }
            } else {
                // Multi-page clean text report
                let paraStyle = NSMutableParagraphStyle()
                paraStyle.lineSpacing = 5
                let bodyAttrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 12),
                    .foregroundColor: inkColor,
                    .paragraphStyle: paraStyle
                ]

                let attributed = NSAttributedString(string: document.extractedText, attributes: bodyAttrs)
                let framesetter = CTFramesetterCreateWithAttributedString(attributed)
                var currentRange = CFRange(location: 0, length: 0)
                var isFirstPage = true

                if attributed.length == 0 {
                    _ = beginNewPage(withTitle: true)
                } else {
                    while currentRange.location < attributed.length {
                    let y = beginNewPage(withTitle: isFirstPage)
                    isFirstPage = false
                    let availableHeight = maxY - y
                    let cg = ctx.cgContext
                    cg.saveGState()
                    cg.textMatrix = .identity
                    cg.translateBy(x: 0, y: pageBounds.height)
                    cg.scaleBy(x: 1, y: -1)
                    let coreTextRect = CGRect(x: margin, y: pageBounds.height - y - availableHeight, width: contentWidth, height: availableHeight)
                    let path = CGMutablePath()
                    path.addRect(coreTextRect)
                    let frame = CTFramesetterCreateFrame(framesetter, currentRange, path, nil)
                    CTFrameDraw(frame, cg)
                    cg.restoreGState()

                    let visible = CTFrameGetVisibleStringRange(frame)
                    if visible.length == 0 { break }
                    currentRange.location += visible.length
                    }
                }
            }
        }
    }

    // MARK: - Helpers

    private static func xmlEscape(_ str: String) -> String {
        str.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&apos;")
    }

    private static func sanitizeFilename(_ name: String) -> String {
        let invalid = CharacterSet(charactersIn: "/\\?%*|\"<>:")
        let cleaned = name.components(separatedBy: invalid).joined(separator: "_").trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? "TableSnap_Export" : String(cleaned.prefix(48))
    }

    private static func sanitizeSheetName(_ name: String) -> String {
        let invalid = CharacterSet(charactersIn: "[]:*?/\\")
        let cleaned = name.components(separatedBy: invalid).joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? "Sheet1" : String(cleaned.prefix(31))
    }
}

/// Pure-Swift RFC-1951/ZIP (Store method 0) archiver for zero-dependency .xlsx packaging.
enum MinimalZipArchive {
    private static let crcTable: [UInt32] = {
        (0..<256).map { i -> UInt32 in
            var c = UInt32(i)
            for _ in 0..<8 {
                c = (c & 1) != 0 ? (0xEDB88320 ^ (c >> 1)) : (c >> 1)
            }
            return c
        }
    }()

    static func crc32(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFFFFFF
        for byte in data {
            let idx = Int((crc ^ UInt32(byte)) & 0xFF)
            crc = crcTable[idx] ^ (crc >> 8)
        }
        return crc ^ 0xFFFFFFFF
    }

    static func makeArchive(entries: [(name: String, data: Data)]) -> Data {
        var archive = Data()
        var centralDirectory = Data()

        for entry in entries {
            let nameData = Data(entry.name.utf8)
            let crc = crc32(entry.data)
            let size = UInt32(entry.data.count)
            let localHeaderOffset = UInt32(archive.count)

            // Local file header
            archive.appendUInt32(0x04034B50)
            archive.appendUInt16(20) // version needed
            archive.appendUInt16(0)  // flags
            archive.appendUInt16(0)  // compression = Store
            archive.appendUInt16(0)  // mod time
            archive.appendUInt16(0)  // mod date
            archive.appendUInt32(crc)
            archive.appendUInt32(size)
            archive.appendUInt32(size)
            archive.appendUInt16(UInt16(nameData.count))
            archive.appendUInt16(0)  // extra len
            archive.append(nameData)
            archive.append(entry.data)

            // Central directory header
            centralDirectory.appendUInt32(0x02014B50)
            centralDirectory.appendUInt16(20) // version made by
            centralDirectory.appendUInt16(20) // version needed
            centralDirectory.appendUInt16(0)  // flags
            centralDirectory.appendUInt16(0)  // compression = Store
            centralDirectory.appendUInt16(0)  // mod time
            centralDirectory.appendUInt16(0)  // mod date
            centralDirectory.appendUInt32(crc)
            centralDirectory.appendUInt32(size)
            centralDirectory.appendUInt32(size)
            centralDirectory.appendUInt16(UInt16(nameData.count))
            centralDirectory.appendUInt16(0)  // extra len
            centralDirectory.appendUInt16(0)  // comment len
            centralDirectory.appendUInt16(0)  // disk start
            centralDirectory.appendUInt16(0)  // internal attr
            centralDirectory.appendUInt32(0)  // external attr
            centralDirectory.appendUInt32(localHeaderOffset)
            centralDirectory.append(nameData)
        }

        let cdOffset = UInt32(archive.count)
        let cdSize = UInt32(centralDirectory.count)
        archive.append(centralDirectory)

        // End of central directory
        archive.appendUInt32(0x06054B50)
        archive.appendUInt16(0)
        archive.appendUInt16(0)
        archive.appendUInt16(UInt16(entries.count))
        archive.appendUInt16(UInt16(entries.count))
        archive.appendUInt32(cdSize)
        archive.appendUInt32(cdOffset)
        archive.appendUInt16(0)

        return archive
    }
}

private extension Data {
    mutating func appendUInt16(_ value: UInt16) {
        var v = value.littleEndian
        Swift.withUnsafeBytes(of: &v) { append(contentsOf: $0) }
    }

    mutating func appendUInt32(_ value: UInt32) {
        var v = value.littleEndian
        Swift.withUnsafeBytes(of: &v) { append(contentsOf: $0) }
    }
}
