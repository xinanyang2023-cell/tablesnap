import Foundation
import UIKit

@MainActor
final class DocumentStore: ObservableObject {
    static let maxFreeScans = 3

    @Published var documents: [ScanDocument] = []
    @Published var freeScansUsed: Int = 0

    private let fileManager = FileManager.default
    private let freeScansKey = "tablesnap.freeScansUsed"

    private var baseDirectory: URL {
        let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = appSupport.appendingPathComponent("TableSnap", isDirectory: true)
        if !fileManager.fileExists(atPath: dir.path) {
            try? fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    private var imagesDirectory: URL {
        let dir = baseDirectory.appendingPathComponent("images", isDirectory: true)
        if !fileManager.fileExists(atPath: dir.path) {
            try? fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    private var documentsFileURL: URL {
        baseDirectory.appendingPathComponent("documents.json")
    }

    init(isUITestMode: Bool = ProcessInfo.processInfo.arguments.contains("-UITestMode")) {
        self.freeScansUsed = UserDefaults.standard.integer(forKey: freeScansKey)
        if isUITestMode {
            self.documents = Self.demoDocuments()
        } else {
            load()
        }
    }

    var remainingFreeScans: Int {
        max(0, Self.maxFreeScans - freeScansUsed)
    }

    func canPerformScan(isPro: Bool) -> Bool {
        isPro || freeScansUsed < Self.maxFreeScans
    }

    func recordScanUsage(isPro: Bool) {
        guard !isPro else { return }
        freeScansUsed += 1
        UserDefaults.standard.set(freeScansUsed, forKey: freeScansKey)
    }

    func add(_ document: ScanDocument, image: UIImage? = nil) -> ScanDocument {
        var doc = document
        if let image {
            doc.imageFileName = saveImage(image, id: doc.id)
        }
        documents.insert(doc, at: 0)
        save()
        return doc
    }

    func update(_ document: ScanDocument) {
        var updated = document
        updated.updatedAt = Date()
        if let idx = documents.firstIndex(where: { $0.id == updated.id }) {
            documents[idx] = updated
            save()
        }
    }

    func delete(_ document: ScanDocument) {
        if let fileName = document.imageFileName {
            let url = imagesDirectory.appendingPathComponent(fileName)
            try? fileManager.removeItem(at: url)
        }
        documents.removeAll { $0.id == document.id }
        save()
    }

    func togglePin(_ document: ScanDocument) {
        guard let idx = documents.firstIndex(where: { $0.id == document.id }) else { return }
        documents[idx].isPinned.toggle()
        save()
    }

    func loadImage(for document: ScanDocument) -> UIImage? {
        guard let fileName = document.imageFileName else { return nil }
        let url = imagesDirectory.appendingPathComponent(fileName)
        guard let data = try? Data(contentsOf: url) else { return nil }
        return UIImage(data: data)
    }

    private func saveImage(_ image: UIImage, id: UUID) -> String? {
        let fileName = "\(id.uuidString).jpg"
        let url = imagesDirectory.appendingPathComponent(fileName)
        guard let data = image.jpegData(compressionQuality: 0.78) else { return nil }
        do {
            try data.write(to: url, options: .atomic)
            return fileName
        } catch {
            return nil
        }
    }

    private func load() {
        guard let data = try? Data(contentsOf: documentsFileURL) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let decoded = try? decoder.decode([ScanDocument].self, from: data) {
            self.documents = decoded
        }
    }

    private func save() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted]
        if let data = try? encoder.encode(documents) {
            try? data.write(to: documentsFileURL, options: .atomic)
        }
    }

    static func demoDocuments() -> [ScanDocument] {
        let now = Date()
        return [
            ScanDocument(
                title: "Q4 Vendor Quote",
                createdAt: now.addingTimeInterval(-1800),
                updatedAt: now.addingTimeInterval(-1800),
                mode: .table,
                engine: .cloudAI,
                grid: TableGrid(hasHeaderRow: true, rows: [
                    ["Item", "SKU", "Qty", "Unit Price", "Total"],
                    ["Ergonomic Chair", "EC-402", "12", "$249.00", "$2,988.00"],
                    ["Standing Desk 60\"", "SD-600", "6", "$520.00", "$3,120.00"],
                    ["Monitor Arm Dual", "MA-210", "12", "$89.50", "$1,074.00"],
                    ["USB-C Dock Pro", "UD-118", "15", "$119.00", "$1,785.00"],
                    ["LED Desk Lamp", "DL-088", "10", "$45.00", "$450.00"]
                ]),
                extractedText: "Item\tSKU\tQty\tUnit Price\tTotal\nErgonomic Chair\tEC-402\t12\t$249.00\t$2,988.00",
                isPinned: true
            ),
            ScanDocument(
                title: "Monthly Expense Sheet",
                createdAt: now.addingTimeInterval(-86400),
                updatedAt: now.addingTimeInterval(-86400),
                mode: .table,
                engine: .onDeviceVision,
                grid: TableGrid(hasHeaderRow: true, rows: [
                    ["Date", "Category", "Vendor", "Amount"],
                    ["2026-12-03", "Cloud Hosting", "Cloudflare", "$25.00"],
                    ["2026-12-08", "Office Supplies", "Staples", "$84.20"],
                    ["2026-12-14", "Client Lunch", "Blue Bottle", "$62.50"],
                    ["2026-12-19", "Travel", "Delta Air", "$412.00"]
                ]),
                extractedText: ""
            ),
            ScanDocument(
                title: "Warehouse Inventory #18",
                createdAt: now.addingTimeInterval(-172800),
                updatedAt: now.addingTimeInterval(-172800),
                mode: .table,
                engine: .onDeviceVision,
                grid: TableGrid(hasHeaderRow: true, rows: [
                    ["Bin", "Product", "In Stock", "Reorder"],
                    ["A-12", "Thermal Labels 4x6", "48", "No"],
                    ["B-04", "Kraft Mailers M", "12", "Yes"],
                    ["C-09", "Bubble Wrap Roll", "31", "No"]
                ]),
                extractedText: ""
            ),
            ScanDocument(
                title: "Signed Lease Addendum",
                createdAt: now.addingTimeInterval(-259200),
                updatedAt: now.addingTimeInterval(-259200),
                mode: .text,
                engine: .onDeviceVision,
                grid: TableGrid(),
                extractedText: """
                COMMERCIAL LEASE ADDENDUM

                1. Extension Term: The lease term is extended for an additional twelve (12) months beginning January 1, 2027 through December 31, 2027.
                2. Monthly Base Rent: Base rent shall remain $2,450.00 per month, payable on the first business day of each calendar month.
                3. Utilities & Maintenance: Tenant remains responsible for metered electricity and internet service; Landlord maintains HVAC and structural roof.
                """
            )
        ]
    }
}
