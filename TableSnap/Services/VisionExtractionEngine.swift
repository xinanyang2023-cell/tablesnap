import Foundation
import UIKit
import Vision
import PDFKit

struct RecognizedTextBox: Equatable {
    let text: String
    /// Top-down normalized rect: x in [0,1], y in [0,1] (0 = top edge)
    let rect: CGRect

    var midY: CGFloat { rect.midY }
    var minX: CGFloat { rect.minX }
    var maxX: CGFloat { rect.maxX }
}

enum VisionTableParser {
    /// Reconstructs a 2D TableGrid from normalized top-down OCR bounding boxes.
    static func parseBoxes(_ boxes: [RecognizedTextBox]) -> TableGrid {
        let cleaned = boxes
            .map { RecognizedTextBox(text: $0.text.trimmingCharacters(in: .whitespacesAndNewlines), rect: $0.rect) }
            .filter { !$0.text.isEmpty }

        guard !cleaned.isEmpty else {
            return TableGrid(hasHeaderRow: true, rows: [["", ""]])
        }

        // 1. Estimate median line height for adaptive row grouping
        let heights = cleaned.map(\.rect.height).sorted()
        let medianHeight = heights[heights.count / 2]
        let rowTolerance = max(medianHeight * 0.65, 0.014)

        // 2. Group into horizontal rows
        let sortedByY = cleaned.sorted { lhs, rhs in
            if abs(lhs.midY - rhs.midY) < rowTolerance * 0.5 {
                return lhs.minX < rhs.minX
            }
            return lhs.midY < rhs.midY
        }

        var rawRows: [[RecognizedTextBox]] = []
        var rowCenters: [CGFloat] = []

        for box in sortedByY {
            if let lastCenter = rowCenters.last, abs(box.midY - lastCenter) <= rowTolerance {
                rawRows[rawRows.count - 1].append(box)
                let row = rawRows[rawRows.count - 1]
                rowCenters[rowCenters.count - 1] = row.map(\.midY).reduce(0, +) / CGFloat(row.count)
            } else {
                rawRows.append([box])
                rowCenters.append(box.midY)
            }
        }

        for i in rawRows.indices {
            rawRows[i].sort { $0.minX < $1.minX }
        }

        // 3. Merge boxes that are very close horizontally inside the same row (same cell words)
        let wordGapThreshold: CGFloat = 0.025
        let mergedRows: [[RecognizedTextBox]] = rawRows.map { row in
            var result: [RecognizedTextBox] = []
            for box in row {
                if let prev = result.last, (box.minX - prev.maxX) < wordGapThreshold {
                    let combinedRect = prev.rect.union(box.rect)
                    result[result.count - 1] = RecognizedTextBox(
                        text: prev.text + " " + box.text,
                        rect: combinedRect
                    )
                } else {
                    result.append(box)
                }
            }
            return result
        }

        // 4. Cluster X-centers across all rows to discover columns
        let allCells = mergedRows.flatMap { $0 }
        let sortedByX = allCells.sorted { $0.minX < $1.minX }

        var columnIntervals: [(minX: CGFloat, maxX: CGFloat)] = []
        let columnOverlapPadding: CGFloat = 0.015

        for cell in sortedByX {
            var matchedIndex: Int?
            var bestOverlap: CGFloat = -1

            for (idx, interval) in columnIntervals.enumerated() {
                let overlapStart = max(interval.minX - columnOverlapPadding, cell.minX)
                let overlapEnd = min(interval.maxX + columnOverlapPadding, cell.maxX)
                let overlap = overlapEnd - overlapStart
                if overlap > 0 && overlap > bestOverlap {
                    bestOverlap = overlap
                    matchedIndex = idx
                }
            }

            if let idx = matchedIndex {
                columnIntervals[idx].minX = min(columnIntervals[idx].minX, cell.minX)
                columnIntervals[idx].maxX = max(columnIntervals[idx].maxX, cell.maxX)
            } else {
                columnIntervals.append((cell.minX, cell.maxX))
            }
        }

        columnIntervals.sort { $0.minX < $1.minX }
        let colCount = max(columnIntervals.count, 1)

        // 5. Place each cell into its closest column
        var gridRows: [[String]] = []
        for row in mergedRows {
            var line = Array(repeating: "", count: colCount)
            for cell in row {
                let cellCenter = cell.rect.midX
                var bestCol = 0
                var bestDist = CGFloat.greatestFiniteMagnitude
                for (idx, interval) in columnIntervals.enumerated() {
                    let colCenter = (interval.minX + interval.maxX) / 2
                    let dist = abs(cellCenter - colCenter)
                    if dist < bestDist {
                        bestDist = dist
                        bestCol = idx
                    }
                }
                if line[bestCol].isEmpty {
                    line[bestCol] = cell.text
                } else {
                    line[bestCol] += " " + cell.text
                }
            }
            gridRows.append(line)
        }

        return TableGrid(hasHeaderRow: gridRows.count > 1, rows: gridRows)
    }

    static func parsePlainText(_ boxes: [RecognizedTextBox]) -> String {
        let cleaned = boxes
            .map { RecognizedTextBox(text: $0.text.trimmingCharacters(in: .whitespacesAndNewlines), rect: $0.rect) }
            .filter { !$0.text.isEmpty }
        guard !cleaned.isEmpty else { return "" }

        let heights = cleaned.map(\.rect.height).sorted()
        let medianHeight = heights[heights.count / 2]
        let rowTolerance = max(medianHeight * 0.65, 0.014)

        let sorted = cleaned.sorted { lhs, rhs in
            if abs(lhs.midY - rhs.midY) < rowTolerance {
                return lhs.minX < rhs.minX
            }
            return lhs.midY < rhs.midY
        }

        var lines: [(y: CGFloat, text: String)] = []
        for box in sorted {
            if let last = lines.last, abs(box.midY - last.y) <= rowTolerance {
                lines[lines.count - 1].text += " " + box.text
            } else {
                lines.append((box.midY, box.text))
            }
        }

        var output = ""
        for (i, line) in lines.enumerated() {
            if i > 0 {
                let gap = line.y - lines[i - 1].y
                output += gap > medianHeight * 1.9 ? "\n\n" : "\n"
            }
            output += line.text
        }
        return output
    }
}

struct ExtractionResult {
    let title: String
    let mode: ScanMode
    let engine: ExtractionEngineKind
    let grid: TableGrid
    let text: String
}

enum ExtractionError: LocalizedError {
    case invalidImage
    case noTextFound
    case networkFailed(String)

    var errorDescription: String? {
        switch self {
        case .invalidImage:
            return String(localized: "error.invalidImage", defaultValue: "Could not read the selected image.")
        case .noTextFound:
            return String(localized: "error.noTextFound", defaultValue: "No readable text or table was detected. Try better lighting or a closer angle.")
        case .networkFailed(let msg):
            return msg
        }
    }
}

final class VisionExtractionEngine {
    func extract(from image: UIImage, mode: ScanMode) async throws -> ExtractionResult {
        guard let cgImage = image.cgImage else {
            throw ExtractionError.invalidImage
        }

        let boxes: [RecognizedTextBox] = try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let request = VNRecognizeTextRequest { request, error in
                    if let error {
                        continuation.resume(throwing: error)
                        return
                    }
                    let observations = (request.results as? [VNRecognizedTextObservation]) ?? []
                    let mapped: [RecognizedTextBox] = observations.compactMap { obs in
                        guard let candidate = obs.topCandidates(1).first else { return nil }
                        // Convert Vision bottom-left origin to top-left origin
                        let box = obs.boundingBox
                        let topDownRect = CGRect(
                            x: box.origin.x,
                            y: 1.0 - box.origin.y - box.size.height,
                            width: box.size.width,
                            height: box.size.height
                        )
                        return RecognizedTextBox(text: candidate.string, rect: topDownRect)
                    }
                    continuation.resume(returning: mapped)
                }
                request.recognitionLevel = .accurate
                request.usesLanguageCorrection = true
                request.automaticallyDetectsLanguage = true

                let handler = VNImageRequestHandler(cgImage: cgImage, orientation: Self.cgOrientation(from: image.imageOrientation))
                do {
                    try handler.perform([request])
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }

        guard !boxes.isEmpty else {
            throw ExtractionError.noTextFound
        }

        let grid = VisionTableParser.parseBoxes(boxes)
        let plainText = VisionTableParser.parsePlainText(boxes)
        let autoTitle = Self.generateTitle(mode: mode, grid: grid, text: plainText)

        return ExtractionResult(
            title: autoTitle,
            mode: mode,
            engine: .onDeviceVision,
            grid: grid,
            text: plainText
        )
    }

    static func renderFirstPage(ofPDF url: URL) -> UIImage? {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        guard let pdf = PDFDocument(url: url), let page = pdf.page(at: 0) else { return nil }
        let pageRect = page.bounds(for: .mediaBox)
        let scale: CGFloat = min(2.5, 2200.0 / max(pageRect.width, pageRect.height, 1))
        let targetSize = CGSize(width: pageRect.width * scale, height: pageRect.height * scale)
        let renderer = UIGraphicsImageRenderer(size: targetSize)
        return renderer.image { ctx in
            UIColor.white.set()
            ctx.fill(CGRect(origin: .zero, size: targetSize))
            ctx.cgContext.translateBy(x: 0, y: targetSize.height)
            ctx.cgContext.scaleBy(x: scale, y: -scale)
            page.draw(with: .mediaBox, to: ctx.cgContext)
        }
    }

    private static func generateTitle(mode: ScanMode, grid: TableGrid, text: String) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d, HH:mm"
        let stamp = formatter.string(from: Date())
        if mode == .text, let firstLine = text.components(separatedBy: .newlines).first?.trimmingCharacters(in: .whitespaces), !firstLine.isEmpty {
            return String(firstLine.prefix(34))
        }
        return mode == .table ? "Table \(stamp)" : "Note \(stamp)"
    }

    private static func cgOrientation(from orientation: UIImage.Orientation) -> CGImagePropertyOrientation {
        switch orientation {
        case .up: return .up
        case .down: return .down
        case .left: return .left
        case .right: return .right
        case .upMirrored: return .upMirrored
        case .downMirrored: return .downMirrored
        case .leftMirrored: return .leftMirrored
        case .rightMirrored: return .rightMirrored
        @unknown default: return .up
        }
    }
}
