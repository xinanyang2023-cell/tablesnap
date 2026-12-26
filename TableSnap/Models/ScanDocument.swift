import Foundation

enum ScanMode: String, Codable, CaseIterable, Identifiable, Hashable {
    case table
    case text

    var id: String { rawValue }

    var localizedTitle: String {
        switch self {
        case .table:
            return String(localized: "mode.table", defaultValue: "Table → Excel")
        case .text:
            return String(localized: "mode.text", defaultValue: "Text → Notes")
        }
    }

    var systemImage: String {
        switch self {
        case .table: return "tablecells"
        case .text: return "doc.text"
        }
    }
}

enum ExtractionEngineKind: String, Codable, Hashable {
    case onDeviceVision
    case cloudAI

    var badgeTitle: String {
        switch self {
        case .onDeviceVision:
            return String(localized: "engine.ondevice", defaultValue: "On-Device")
        case .cloudAI:
            return String(localized: "engine.cloudai", defaultValue: "AI Precision")
        }
    }
}

struct TableGrid: Codable, Equatable, Hashable {
    var hasHeaderRow: Bool
    var rows: [[String]]

    init(hasHeaderRow: Bool = true, rows: [[String]] = [["", ""], ["", ""]]) {
        self.hasHeaderRow = hasHeaderRow
        self.rows = rows.isEmpty ? [["", ""]] : rows
    }

    var rowCount: Int { rows.count }

    var columnCount: Int {
        max(rows.map(\.count).max() ?? 0, 1)
    }

    var normalizedRows: [[String]] {
        let cols = columnCount
        return rows.map { row in
            if row.count >= cols { return Array(row.prefix(cols)) }
            return row + Array(repeating: "", count: cols - row.count)
        }
    }

    mutating func normalize() {
        rows = normalizedRows
    }

    mutating func updateCell(row: Int, col: Int, value: String) {
        normalize()
        guard row >= 0, row < rows.count, col >= 0, col < columnCount else { return }
        rows[row][col] = value
    }

    mutating func addRow() {
        normalize()
        rows.append(Array(repeating: "", count: columnCount))
    }

    mutating func deleteRow(at index: Int) {
        guard rows.count > 1, index >= 0, index < rows.count else { return }
        rows.remove(at: index)
    }

    mutating func addColumn() {
        normalize()
        for i in rows.indices {
            rows[i].append("")
        }
    }

    mutating func deleteColumn(at index: Int) {
        normalize()
        guard columnCount > 1, index >= 0, index < columnCount else { return }
        for i in rows.indices {
            rows[i].remove(at: index)
        }
    }

    func numericSum(forColumn col: Int) -> Double? {
        let dataRows = hasHeaderRow && rows.count > 1 ? Array(rows.dropFirst()) : rows
        var sum = 0.0
        var numericCount = 0
        for row in dataRows {
            guard col < row.count else { continue }
            if let value = Self.parseNumber(row[col]) {
                sum += value
                numericCount += 1
            }
        }
        return numericCount >= 2 ? sum : nil
    }

    static func parseNumber(_ raw: String) -> Double? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let cleaned = trimmed
            .replacingOccurrences(of: "$", with: "")
            .replacingOccurrences(of: "€", with: "")
            .replacingOccurrences(of: "£", with: "")
            .replacingOccurrences(of: "¥", with: "")
            .replacingOccurrences(of: ",", with: "")
            .replacingOccurrences(of: "%", with: "")
            .replacingOccurrences(of: " ", with: "")
        return Double(cleaned)
    }

    static func columnLetter(_ index: Int) -> String {
        var n = index
        var result = ""
        repeat {
            let remainder = n % 26
            let scalar = UnicodeScalar(65 + remainder)!
            result = String(Character(scalar)) + result
            n = (n / 26) - 1
        } while n >= 0
        return result
    }
}

struct ScanDocument: Identifiable, Codable, Equatable, Hashable {
    var id: UUID
    var title: String
    var createdAt: Date
    var updatedAt: Date
    var mode: ScanMode
    var engine: ExtractionEngineKind
    var grid: TableGrid
    var extractedText: String
    var imageFileName: String?
    var isPinned: Bool

    init(
        id: UUID = UUID(),
        title: String,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        mode: ScanMode,
        engine: ExtractionEngineKind = .onDeviceVision,
        grid: TableGrid = TableGrid(),
        extractedText: String = "",
        imageFileName: String? = nil,
        isPinned: Bool = false
    ) {
        self.id = id
        self.title = title
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.mode = mode
        self.engine = engine
        self.grid = grid
        self.extractedText = extractedText
        self.imageFileName = imageFileName
        self.isPinned = isPinned
    }

    var previewSubtitle: String {
        switch mode {
        case .table:
            let rows = grid.rowCount
            let cols = grid.columnCount
            return "\(rows) × \(cols)"
        case .text:
            let words = extractedText.split(whereSeparator: \.isWhitespace).count
            return String(localized: "doc.words", defaultValue: "\(words) words")
        }
    }
}
